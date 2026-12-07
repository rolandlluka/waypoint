defmodule Waypoint.GapsTest do
  use Waypoint.DataCase, async: true

  import Waypoint.ClaudeStubs
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Profiles, Taxonomy}
  alias Waypoint.Gaps.GoalSkill

  setup do
    import_graph!()
    elixir = custom_skill_fixture(%{name: "Elixir"})
    custom_skill_fixture(%{name: "Phoenix", parent_id: elixir.id})

    profile =
      profile_fixture(%{goal_kind: :stack, goal: "Backend developer on an Elixir team"})

    profile_skill_fixture(profile, Taxonomy.get_skill_by_name("MySQL"), %{level: :advanced})

    %{profile: profile, elixir: elixir}
  end

  describe "read_goal/2" do
    test "adds the targets Claude picks with their reasons", %{profile: profile} do
      stub_claude_json(%{
        "targets" => [
          %{"skill" => "Elixir", "level" => "working", "reason" => "The team's language."},
          %{"skill" => "Kafka Streams", "level" => "working", "reason" => "Not in the graph."}
        ]
      })

      assert {:ok, %{source: :agent, added: [target], dropped: ["Kafka Streams"]}} =
               Gaps.read_goal(Profiles.get_profile!(profile.id))

      assert %GoalSkill{origin: :agent, level: :working, reason: "The team's language."} = target
      assert target.skill.name == "Elixir"
    end

    @tag :capture_log
    test "falls back to the rule-based matcher when Claude fails", %{profile: profile} do
      stub_claude_status(503)

      assert {:ok, %{source: :rules, added: added, fallback_reason: {:http_status, 503}}} =
               Gaps.read_goal(Profiles.get_profile!(profile.id))

      assert length(added) == 6
      assert Enum.all?(added, &(&1.origin == :goal and is_nil(&1.reason)))
    end

    test "falls back when Claude picks nothing from the graph", %{profile: profile} do
      stub_claude_json(%{"targets" => []})

      assert {:ok, %{source: :rules, fallback_reason: :no_valid_targets}} =
               Gaps.read_goal(Profiles.get_profile!(profile.id))
    end
  end

  describe "suggest_targets/1" do
    test "adds the skills the goal needs", %{profile: profile} do
      assert {:ok, added} = Gaps.suggest_targets(profile)

      names = added |> Enum.map(& &1.skill.name) |> Enum.sort()
      assert names == ["Docker", "Elixir", "Git", "Phoenix", "REST API", "SQL"]
      assert Enum.all?(added, &(&1.origin == :goal))
    end

    test "keeps targets already there and adds nothing twice", %{profile: profile} do
      {:ok, _} = Gaps.suggest_targets(profile)
      assert {:ok, []} = Gaps.suggest_targets(profile)
      assert length(Gaps.list_targets(profile)) == 6
    end

    test "leaves a target someone adjusted alone", %{profile: profile, elixir: elixir} do
      {:ok, target} = Gaps.add_target(profile, %{skill_id: elixir.id, level: :expert})
      {:ok, added} = Gaps.suggest_targets(profile)

      refute Enum.any?(added, &(&1.skill_id == elixir.id))
      assert %GoalSkill{level: :expert, origin: :user} = Gaps.get_target!(profile, target.id)
    end
  end

  describe "targets by hand" do
    test "add_target/2 adds a target marked as the user's", %{profile: profile} do
      kotlin = Taxonomy.get_skill_by_name("Kotlin")

      assert {:ok, %GoalSkill{origin: :user, level: :beginner, skill: %{name: "Kotlin"}}} =
               Gaps.add_target(profile, %{skill_id: kotlin.id, level: "beginner"})
    end

    test "add_target/2 rejects duplicates and unknown skills", %{profile: profile, elixir: elixir} do
      {:ok, _} = Gaps.add_target(profile, %{skill_id: elixir.id, level: :working})

      assert {:error, changeset} =
               Gaps.add_target(profile, %{skill_id: elixir.id, level: :working})

      assert "is already a target" in errors_on(changeset).skill_id

      assert {:error, changeset} = Gaps.add_target(profile, %{skill_id: -1, level: :working})
      assert "does not exist" in errors_on(changeset).skill_id
    end

    test "update_target_level/2 and remove_target/1", %{profile: profile, elixir: elixir} do
      {:ok, target} = Gaps.add_target(profile, %{skill_id: elixir.id, level: :working})

      assert {:ok, %GoalSkill{level: :advanced}} =
               Gaps.update_target_level(target, %{level: "advanced"})

      assert {:ok, _} = Gaps.remove_target(target)
      assert Gaps.list_targets(profile) == []
    end

    test "get_target!/2 only finds targets of that profile", %{elixir: elixir} do
      other = profile_fixture(%{name: "Other"})
      {:ok, target} = Gaps.add_target(other, %{skill_id: elixir.id, level: :working})

      assert_raise Ecto.NoResultsError, fn ->
        Gaps.get_target!(profile_fixture(%{name: "Third"}), target.id)
      end
    end
  end

  test "analyze/1 reports missing skills and what is covered", %{profile: profile} do
    {:ok, _} = Gaps.suggest_targets(profile)
    gaps = Gaps.analyze(Profiles.get_profile!(profile.id))

    by_name = Map.new(gaps, &{&1.skill.name, &1})
    assert by_name["Elixir"].status == :missing
    assert by_name["SQL"].status == :met
    assert {:working, %{name: "MySQL"}} = by_name["SQL"].credit
    assert %{missing: 5, met: 1} = Gaps.summary(gaps)
  end

  test "a custom skill that is a target can't be removed from the graph", %{
    profile: profile,
    elixir: elixir
  } do
    phoenix = Taxonomy.get_skill_by_name("Phoenix")
    {:ok, _} = Gaps.add_target(profile, %{skill_id: phoenix.id, level: :working})

    assert {:error, :in_use} = Taxonomy.delete_custom_skill(phoenix)
    assert {:error, :has_children} = Taxonomy.delete_custom_skill(elixir)
  end
end
