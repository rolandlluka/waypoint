defmodule Waypoint.PathsTest do
  use Waypoint.DataCase, async: true

  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles, Taxonomy}
  alias Waypoint.Paths.{Diff, LearningStep, Progress, Session, StudySession}

  setup do
    import_graph!()
    elixir = custom_skill_fixture(%{name: "Elixir"})
    custom_skill_fixture(%{name: "Phoenix", parent_id: elixir.id})

    profile =
      profile_fixture(%{
        goal_kind: :stack,
        goal: "Elixir",
        years_experience: 6,
        daily_minutes: 20
      })

    {:ok, _} = Gaps.suggest_targets(profile)

    %{profile: Profiles.get_profile!(profile.id), elixir: elixir}
  end

  defp reload(profile), do: Profiles.get_profile!(profile.id)

  defp at(date), do: DateTime.new!(date, ~T[09:00:00])

  defp level_of(profile, skill) do
    case Enum.find(reload(profile).skills, &(&1.skill_id == skill.id)) do
      nil -> nil
      profile_skill -> profile_skill.level
    end
  end

  describe "build_path/2" do
    test "stores ordered steps for the gaps", %{profile: profile} do
      assert {:ok, %{steps: steps}} = Paths.build_path(profile)

      assert [%LearningStep{position: 1, level: :aware, skill: %{name: "Elixir"}} | _] = steps
      assert Enum.map(steps, & &1.position) == Enum.to_list(1..6)
    end

    test "reports when there is nothing to learn", %{profile: profile} do
      for target <- Gaps.list_targets(profile), do: Gaps.remove_target(target)

      assert {:error, :no_gaps} = Paths.build_path(profile)
    end

    test "drops unfinished steps when no gaps are left", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_step(profile, first)
      for target <- Gaps.list_targets(profile), do: Gaps.remove_target(target)

      assert {:ok, %{steps: [kept], diff: diff}} = Paths.build_path(reload(profile))
      assert kept.id == first.id
      assert length(diff.removed) == 5

      for step <- Paths.list_steps(profile), do: {:ok, _} = Paths.reopen_step(profile, step)
      assert {:ok, %{steps: []}} = Paths.build_path(reload(profile))
    end

    test "drops every step of a path nobody started when no gaps are left", %{
      profile: profile
    } do
      {:ok, _} = Paths.build_path(profile)
      for target <- Gaps.list_targets(profile), do: Gaps.remove_target(target)

      assert {:ok, %{steps: [], diff: %{removed: [_ | _]}}} = Paths.build_path(reload(profile))
      assert {:error, :no_gaps} = Paths.build_path(reload(profile))
    end

    test "keeps finished steps first and replans the rest", %{profile: profile, elixir: elixir} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_step(profile, first)

      {:ok, _} =
        Gaps.add_target(profile, %{
          skill_id: Taxonomy.get_skill_by_name("Git").id,
          level: :beginner
        })

      {:ok, %{steps: steps, diff: diff}} = Paths.build_path(reload(profile))

      assert [%LearningStep{id: id, position: 1, completed_at: %DateTime{}} | rest] = steps
      assert id == first.id
      assert Enum.all?(rest, &is_nil(&1.completed_at))
      assert level_of(profile, elixir) == :aware
      assert [%{skill: %{name: "Git"}}, %{skill: %{name: "Git"}}] = diff.added
      assert diff.removed == []
    end

    test "resets the planned finish to the new projection", %{profile: profile} do
      {:ok, %{steps: steps}} = Paths.build_path(profile, today: ~D[2026-12-01])
      assert %Progress{status: :behind} = Paths.progress(profile, steps, today: ~D[2026-12-05])

      {:ok, %{steps: steps}} = Paths.build_path(profile, today: ~D[2026-12-05])
      assert %Progress{status: :on_track} = Paths.progress(profile, steps, today: ~D[2026-12-05])
    end
  end

  describe "progress" do
    test "missed days show as days behind", %{profile: profile} do
      {:ok, %{steps: steps}} = Paths.build_path(profile, today: ~D[2026-12-01])

      assert %Progress{days_behind: 0} = Paths.progress(profile, steps, today: ~D[2026-12-01])
      assert %Progress{days_behind: 3} = Paths.progress(profile, steps, today: ~D[2026-12-04])
    end

    test "complete_step/3 marks the step done and raises the skill", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [first, second | _]}} = Paths.build_path(profile)

      assert {:ok, %LearningStep{completed_at: %DateTime{}}} = Paths.complete_step(profile, first)
      assert level_of(profile, elixir) == :aware

      steps = Paths.list_steps(profile)
      assert %Progress{done_count: 1, next_step: %{id: next_id}} = Paths.progress(profile, steps)
      assert next_id == second.id
    end

    test "complete_step/3 never lowers a higher level", %{profile: profile, elixir: elixir} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      profile_skill_fixture(profile, elixir, %{level: :advanced})

      {:ok, _} = Paths.complete_step(profile, first)

      assert level_of(profile, elixir) == :advanced
    end

    test "reopen_step/2 takes the level back", %{profile: profile, elixir: elixir} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, done} = Paths.complete_step(profile, first)

      assert {:ok, %LearningStep{completed_at: nil}} = Paths.reopen_step(profile, done)
      assert level_of(profile, elixir) == nil
    end

    test "reopen_step/2 keeps a level the developer recorded themselves", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      profile_skill_fixture(profile, elixir, %{level: :aware, years: 2})

      {:ok, done} = Paths.complete_step(profile, first)
      assert %LearningStep{raised_skill: false} = done

      {:ok, _} = Paths.reopen_step(profile, done)
      assert [%{level: :aware, years: 2}] = reload(profile).skills
    end

    test "reopen_step/2 puts back the level the skill had before", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [_aware, beginner | _]}} = Paths.build_path(profile)
      profile_skill_fixture(profile, elixir, %{level: :aware})

      {:ok, done} = Paths.complete_step(profile, beginner)
      assert level_of(profile, elixir) == :beginner

      {:ok, _} = Paths.reopen_step(profile, done)
      assert level_of(profile, elixir) == :aware
    end

    test "a path where every step is done is complete", %{profile: profile} do
      {:ok, %{steps: steps}} = Paths.build_path(profile)
      for step <- steps, do: {:ok, _} = Paths.complete_step(profile, step)

      assert %Progress{status: :done} = Paths.progress(profile, Paths.list_steps(profile))
      assert {:ok, %{steps: kept}} = Paths.build_path(reload(profile))
      assert length(kept) == 6
    end
  end

  describe "study sessions" do
    test "the next session is the first unfinished step's, within the daily minutes", %{
      profile: profile
    } do
      {:ok, %{steps: [first | _] = steps}} = Paths.build_path(profile)

      assert %Session{step: %{id: id}, number: 1, total: 2, minutes: 20} =
               Paths.next_session(profile, steps)

      assert id == first.id
      assert first.minutes == 40
    end

    test "a session records progress without finishing the step early", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)

      assert {:ok, %{session: %StudySession{minutes: 20}, step_done?: false}} =
               Paths.complete_session(profile, first)

      assert [%LearningStep{minutes_done: 20, sessions_done: 1, completed_at: nil} | _] =
               Paths.list_steps(profile)

      assert level_of(profile, elixir) == nil
      assert %Session{number: 2} = Paths.next_session(profile, Paths.list_steps(profile))
    end

    test "the session that covers the step finishes it and raises the skill", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_session(profile, first)

      assert {:ok, %{step_done?: true, step: %LearningStep{completed_at: %DateTime{}}}} =
               Paths.complete_session(profile, Paths.get_step!(profile, first.id))

      assert level_of(profile, elixir) == :aware

      assert {:error, :step_done} =
               Paths.complete_session(profile, Paths.get_step!(profile, first.id))
    end

    test "undoing the last session reopens the step and takes the level back", %{
      profile: profile,
      elixir: elixir
    } do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_session(profile, first)

      {:ok, %{session: last}} =
        Paths.complete_session(profile, Paths.get_step!(profile, first.id))

      assert {:ok, _} = Paths.undo_session(profile, last)

      assert %LearningStep{completed_at: nil, minutes_done: 20, sessions_done: 1} =
               Paths.get_step!(profile, first.id)

      assert level_of(profile, elixir) == nil
    end

    test "undoing an earlier session only takes its minutes back", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, %{session: session}} = Paths.complete_session(profile, first)

      assert {:ok, _} = Paths.undo_session(profile, session)
      assert %LearningStep{minutes_done: 0, sessions_done: 0} = Paths.get_step!(profile, first.id)
    end

    test "reopening a finished step clears its sessions", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_session(profile, first)
      {:ok, %{step: done}} = Paths.complete_session(profile, Paths.get_step!(profile, first.id))

      {:ok, _} = Paths.reopen_step(profile, done)

      assert %LearningStep{completed_at: nil, minutes_done: 0} =
               Paths.get_step!(profile, first.id)
    end

    test "sessions carry over when the path is rebuilt", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_session(profile, first)

      {:ok, %{steps: [rebuilt | _]}} = Paths.build_path(reload(profile))

      assert rebuilt.id != first.id
      assert %LearningStep{minutes_done: 20, sessions_done: 1} = rebuilt
    end

    test "sessions_on/2 lists one day's sessions, latest first", %{profile: profile} do
      {:ok, %{steps: [first, second | _]}} = Paths.build_path(profile)
      {:ok, _} = Paths.complete_session(profile, first, now: at(~D[2026-12-01]))

      {:ok, %{session: earlier}} =
        Paths.complete_session(profile, Paths.get_step!(profile, first.id),
          now: at(~D[2026-12-02])
        )

      {:ok, %{session: later}} =
        Paths.complete_session(profile, second, now: ~U[2026-12-02 18:00:00Z])

      assert Enum.map(Paths.sessions_on(profile, ~D[2026-12-02]), & &1.id) == [
               later.id,
               earlier.id
             ]

      assert Paths.sessions_on(profile, ~D[2026-12-03]) == []
    end

    test "doing today's session keeps the path on track", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile, today: ~D[2026-12-01])
      {:ok, _} = Paths.complete_session(profile, first, now: at(~D[2026-12-01]))
      steps = Paths.list_steps(profile)

      assert %Progress{status: :on_track, days_behind: 0} =
               Paths.progress(profile, steps, today: ~D[2026-12-01])

      assert %Progress{status: :on_track} = Paths.progress(profile, steps, today: ~D[2026-12-02])
      assert %Progress{days_behind: 1} = Paths.progress(profile, steps, today: ~D[2026-12-03])
    end

    test "a second session on the same day puts the path ahead", %{profile: profile} do
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile, today: ~D[2026-12-01])
      {:ok, _} = Paths.complete_session(profile, first, now: at(~D[2026-12-01]))

      {:ok, _} =
        Paths.complete_session(profile, Paths.get_step!(profile, first.id),
          now: at(~D[2026-12-01])
        )

      assert %Progress{status: :ahead, days_behind: -1} =
               Paths.progress(profile, Paths.list_steps(profile), today: ~D[2026-12-01])
    end

    test "a short last session of a step does not put the path behind", %{profile: profile} do
      {:ok, profile} = Profiles.update_profile(profile, %{daily_minutes: 30})
      {:ok, %{steps: [first | _]}} = Paths.build_path(profile, today: ~D[2026-12-01])
      {:ok, _} = Paths.complete_session(profile, first, now: at(~D[2026-12-01]))

      {:ok, %{session: %{minutes: 10}, step_done?: true}} =
        Paths.complete_session(profile, Paths.get_step!(profile, first.id),
          now: at(~D[2026-12-02])
        )

      assert %Progress{status: :on_track} =
               Paths.progress(profile, Paths.list_steps(profile), today: ~D[2026-12-02])
    end
  end

  describe "preview_rebuild/3" do
    test "is unchanged right after a build and while working through it", %{profile: profile} do
      {:ok, %{steps: [first | _] = steps}} = Paths.build_path(profile)
      assert Paths.preview_rebuild(profile, steps) == :unchanged

      {:ok, _} = Paths.complete_step(profile, first)
      assert Paths.preview_rebuild(reload(profile), Paths.list_steps(profile)) == :unchanged
    end

    test "shows what a new target would change", %{profile: profile} do
      {:ok, %{steps: steps}} = Paths.build_path(profile)
      git = Taxonomy.get_skill_by_name("Git")
      {:ok, _} = Gaps.add_target(profile, %{skill_id: git.id, level: :aware})

      assert {:changed, %Diff{added: [%{skill: %{name: "Git"}}]}} =
               Paths.preview_rebuild(profile, steps)
    end
  end

  test "schedule/3 uses the profile's daily minutes", %{profile: profile} do
    {:ok, %{steps: steps}} = Paths.build_path(profile)
    plan = Paths.schedule(profile, steps, today: ~D[2026-12-08])

    assert plan.total_minutes == Enum.sum_by(steps, & &1.minutes)
    assert plan.days == Enum.sum_by(steps, &div(&1.minutes + 19, 20))
    assert plan.finishes_on == Date.add(~D[2026-12-08], plan.days - 1)
  end
end
