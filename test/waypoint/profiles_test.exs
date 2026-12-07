defmodule Waypoint.ProfilesTest do
  use Waypoint.DataCase, async: true

  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Profiles, Taxonomy}
  alias Waypoint.Profiles.{Profile, ProfileSkill}

  setup do
    import_graph!()
    :ok
  end

  describe "profiles" do
    test "create_profile/1 stores experience and goal" do
      assert {:ok, %Profile{} = profile} =
               Profiles.create_profile(valid_profile_attributes(%{name: "  Ana  "}))

      assert profile.name == "Ana"
      assert profile.goal_kind == :stack
      assert profile.daily_minutes == 20
    end

    test "create_profile/1 validates the goal and time budget" do
      attrs = valid_profile_attributes(%{goal: "x", goal_kind: :hobby, daily_minutes: 1})

      assert {:error, changeset} = Profiles.create_profile(attrs)
      errors = errors_on(changeset)
      assert errors.goal != []
      assert errors.goal_kind == ["is invalid"]
      assert errors.daily_minutes == ["must be greater than or equal to 5"]
    end

    test "update_profile/2 changes the goal" do
      profile = profile_fixture()

      assert {:ok, profile} =
               Profiles.update_profile(profile, %{goal_kind: :role, goal: "Staff engineer"})

      assert %Profile{goal_kind: :role, goal: "Staff engineer"} = profile
    end

    test "delete_profile/1 removes the profile and its skills" do
      profile = profile_fixture()
      profile_skill_fixture(profile, Taxonomy.get_skill_by_name("PHP"))

      assert {:ok, _} = Profiles.delete_profile(profile)
      assert Repo.aggregate(ProfileSkill, :count) == 0
    end
  end

  describe "profile skills" do
    setup do
      %{profile: profile_fixture()}
    end

    test "add_skill/2 adds a skill with level and years", %{profile: profile} do
      php = Taxonomy.get_skill_by_name("PHP")

      assert {:ok, profile_skill} =
               Profiles.add_skill(profile, %{skill_id: php.id, level: "expert", years: 6})

      assert %ProfileSkill{level: :expert, years: 6, skill: %{name: "PHP"}} = profile_skill
    end

    test "add_skill/2 rejects the same skill twice", %{profile: profile} do
      php = Taxonomy.get_skill_by_name("PHP")
      profile_skill_fixture(profile, php)

      assert {:error, changeset} =
               Profiles.add_skill(profile, %{skill_id: php.id, level: :expert})

      assert "is already in this profile" in errors_on(changeset).skill_id
    end

    test "add_skill/2 rejects a skill that is not in the graph", %{profile: profile} do
      assert {:error, changeset} = Profiles.add_skill(profile, %{skill_id: -1, level: :working})
      assert "does not exist" in errors_on(changeset).skill_id
    end

    test "add_skill/2 rejects an unknown level", %{profile: profile} do
      php = Taxonomy.get_skill_by_name("PHP")

      assert {:error, changeset} = Profiles.add_skill(profile, %{skill_id: php.id, level: "guru"})
      assert errors_on(changeset).level == ["is invalid"]
    end

    test "get_profile!/1 lists skills strongest first", %{profile: profile} do
      profile_skill_fixture(profile, Taxonomy.get_skill_by_name("Redis"), %{level: :beginner})
      profile_skill_fixture(profile, Taxonomy.get_skill_by_name("PHP"), %{level: :expert})
      profile_skill_fixture(profile, Taxonomy.get_skill_by_name("Docker"), %{level: :working})

      assert ["PHP", "Docker", "Redis"] =
               Enum.map(Profiles.get_profile!(profile.id).skills, & &1.skill.name)
    end

    test "update_skill/2 changes the level", %{profile: profile} do
      profile_skill = profile_skill_fixture(profile, Taxonomy.get_skill_by_name("PHP"))

      assert {:ok, %ProfileSkill{level: :advanced}} =
               Profiles.update_skill(profile_skill, %{level: "advanced"})
    end

    test "get_profile_skill!/2 only finds skills of that profile", %{profile: profile} do
      other = profile_fixture(%{name: "Other"})
      profile_skill = profile_skill_fixture(other, Taxonomy.get_skill_by_name("PHP"))

      assert_raise Ecto.NoResultsError, fn ->
        Profiles.get_profile_skill!(profile, profile_skill.id)
      end
    end

    test "a custom skill in a profile can't be removed from the graph", %{profile: profile} do
      elixir = custom_skill_fixture(%{name: "Elixir"})
      profile_skill_fixture(profile, elixir)

      assert {:error, :in_use} = Taxonomy.delete_custom_skill(elixir)
    end
  end

  describe "levels from progress" do
    setup do
      %{profile: profile_fixture(), php: Taxonomy.get_skill_by_name("PHP")}
    end

    test "raise_skill_level/3 adds or raises, never lowers", %{profile: profile, php: php} do
      assert {:ok, %ProfileSkill{level: :aware}} =
               Profiles.raise_skill_level(profile, php.id, :aware)

      assert {:ok, %ProfileSkill{level: :working}} =
               Profiles.raise_skill_level(profile, php.id, :working)

      assert {:ok, %ProfileSkill{level: :working}} =
               Profiles.raise_skill_level(profile, php.id, :beginner)
    end

    test "lower_skill_level/3 steps down only from that level", %{profile: profile, php: php} do
      profile_skill_fixture(profile, php, %{level: :beginner})

      assert {:ok, %ProfileSkill{level: :beginner}} =
               Profiles.lower_skill_level(profile, php.id, :working)

      assert {:ok, %ProfileSkill{level: :aware}} =
               Profiles.lower_skill_level(profile, php.id, :beginner)

      assert {:ok, _deleted} = Profiles.lower_skill_level(profile, php.id, :aware)
      assert Profiles.get_profile!(profile.id).skills == []
    end
  end

  test "previous_level/1 steps down and stops below aware" do
    assert ProfileSkill.previous_level(:working) == :beginner
    assert ProfileSkill.previous_level(:aware) == nil
  end

  test "levels rank from aware to expert" do
    assert ProfileSkill.levels() == [:aware, :beginner, :working, :advanced, :expert]
    assert ProfileSkill.rank(:aware) == 1
    assert ProfileSkill.rank(:expert) == 5
  end
end
