defmodule Waypoint.PathsTest do
  use Waypoint.DataCase, async: true

  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles, Taxonomy}
  alias Waypoint.Paths.LearningStep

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

    %{profile: Profiles.get_profile!(profile.id)}
  end

  test "build_path/1 stores ordered steps for the gaps", %{profile: profile} do
    assert {:ok, steps} = Paths.build_path(profile)

    assert [%LearningStep{position: 1, level: :aware, skill: %{name: "Elixir"}} | _] = steps
    assert Enum.map(steps, & &1.position) == Enum.to_list(1..length(steps))
    assert length(steps) == 6
  end

  test "build_path/1 replaces the previous path", %{profile: profile} do
    {:ok, _} = Paths.build_path(profile)
    elixir = Taxonomy.get_skill_by_name("Elixir")
    profile_skill_fixture(profile, elixir, %{level: :beginner})

    {:ok, steps} = Paths.build_path(Profiles.get_profile!(profile.id))

    assert length(steps) == 4
    assert length(Paths.list_steps(profile)) == 4
  end

  test "build_path/1 reports when there is nothing to learn", %{profile: profile} do
    for target <- Gaps.list_targets(profile), do: Gaps.remove_target(target)

    assert {:error, :no_gaps} = Paths.build_path(profile)
  end

  test "schedule/3 uses the profile's daily minutes", %{profile: profile} do
    {:ok, steps} = Paths.build_path(profile)
    plan = Paths.schedule(profile, steps, ~D[2026-12-08])

    assert plan.total_minutes == Enum.sum_by(steps, & &1.minutes)
    assert plan.days == div(plan.total_minutes + 19, 20)
    assert plan.finishes_on == Date.add(~D[2026-12-08], plan.days - 1)
  end
end
