defmodule WaypointWeb.ProfileLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles, Taxonomy}

  setup do
    import_graph!()
    :ok
  end

  describe "index" do
    test "lists profiles and links to a new one", %{conn: conn} do
      profile = profile_fixture()
      {:ok, view, _html} = live(conn, ~p"/profiles")

      assert has_element?(view, "#profiles-#{profile.id}")
      assert has_element?(view, "#new-profile")
    end

    test "shows an empty state", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles")

      assert has_element?(view, "#profiles-empty")
    end
  end

  describe "form" do
    test "creates a profile and opens it", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles/new")

      {:ok, show, _html} =
        view
        |> form("#profile-form", profile: valid_profile_attributes(%{name: "Ana"}))
        |> render_submit()
        |> follow_redirect(conn)

      assert has_element?(show, "#goal")
      assert [%{name: "Ana"}] = Profiles.list_profiles()
    end

    test "shows errors while typing", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles/new")

      html = view |> form("#profile-form", profile: %{goal: "x"}) |> render_change()

      assert html =~ "should be at least 3 character(s)"
    end

    test "edits the goal of a profile with a path and asks to read it again", %{conn: conn} do
      profile = profile_fixture()
      git = Taxonomy.get_skill_by_name("Git")
      {:ok, _} = Gaps.add_target(profile, %{skill_id: git.id, level: :beginner})
      {:ok, _} = Paths.build_path(Profiles.get_profile!(profile.id))
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/edit")

      view
      |> form("#profile-form", profile: %{goal_kind: "role", goal: "Staff engineer"})
      |> render_submit()

      assert_redirect(view, ~p"/profiles/#{profile}/gaps")
      assert %{goal_kind: :role, goal: "Staff engineer"} = Profiles.get_profile!(profile.id)
    end

    test "while setting up, editing the goal goes on to the skills step", %{conn: conn} do
      profile = profile_fixture()
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/edit")
      assert has_element?(view, ~s(#setup-step-goal[aria-current="step"]))

      view |> form("#profile-form", profile: %{goal: "Staff engineer"}) |> render_submit()

      assert_redirect(view, ~p"/profiles/#{profile}")
    end

    test "returns to the profile when the goal is unchanged", %{conn: conn} do
      profile = profile_fixture()
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/edit")

      view |> form("#profile-form", profile: %{daily_minutes: 45}) |> render_submit()

      assert_redirect(view, ~p"/profiles/#{profile}")
    end
  end

  describe "show" do
    setup do
      %{profile: profile_fixture()}
    end

    test "adds a skill", %{conn: conn, profile: profile} do
      php = Taxonomy.get_skill_by_name("PHP")
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      pick_skill(view, "skill-picker", php)

      view
      |> form("#add-skill-form", profile_skill: %{level: "expert", years: 6})
      |> render_submit()

      [profile_skill] = Profiles.get_profile!(profile.id).skills
      assert has_element?(view, "#profile_skills-#{profile_skill.id}")
    end

    test "searches the skills it can add", %{conn: conn, profile: profile} do
      php = Taxonomy.get_skill_by_name("PHP")
      laravel = Taxonomy.get_skill_by_name("Laravel")
      python = Taxonomy.get_skill_by_name("Python")
      profile_skill_fixture(profile, php)
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      refute has_element?(view, "#skill-picker-options")

      view |> element("#skill-picker-search") |> render_focus()
      assert has_element?(view, "#skill-picker-option-#{python.id}")

      view |> element("#skill-picker-search") |> render_change(%{"skill_search" => "php"})
      refute has_element?(view, "#skill-picker-option-#{php.id}")
      refute has_element?(view, "#skill-picker-option-#{python.id}")
      assert has_element?(view, "#skill-picker-option-#{laravel.id}", "in PHP")

      view |> element("#skill-picker-search") |> render_change(%{"skill_search" => "cobol"})
      assert has_element?(view, "#skill-picker-no-match")

      render_hook(view, "close_skills", %{})
      refute has_element?(view, "#skill-picker-options")
    end

    test "adds a skill typed in full without picking it", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view |> element("#skill-picker-search") |> render_change(%{"skill_search" => "python"})
      view |> form("#add-skill-form", profile_skill: %{level: "beginner"}) |> render_submit()

      assert [%{level: :beginner, skill: %{name: "Python"}}] =
               Profiles.get_profile!(profile.id).skills

      assert has_element?(view, ~s(#skill-picker-search[value=""]))
    end

    test "adds a skill missing from the graph from the picker", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view |> element("#skill-picker-search") |> render_change(%{"skill_search" => "Elm"})
      view |> element("#skill-picker-create") |> render_click()
      view |> form("#add-skill-form", profile_skill: %{level: "beginner"}) |> render_submit()

      assert [%{level: :beginner, skill: %{name: "Elm", source: :custom}}] =
               Profiles.get_profile!(profile.id).skills
    end

    test "asks for a skill when none is picked", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view |> element("#skill-picker-search") |> render_change(%{"skill_search" => "pyth"})
      view |> form("#add-skill-form", profile_skill: %{level: "beginner"}) |> render_submit()

      assert has_element?(view, "#skill-picker", "Pick a skill from the list")
      assert Profiles.get_profile!(profile.id).skills == []
    end

    test "changes a level in place", %{conn: conn, profile: profile} do
      profile_skill = profile_skill_fixture(profile, Taxonomy.get_skill_by_name("PHP"))
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view
      |> form("#level-form-#{profile_skill.id}", %{level: "expert"})
      |> render_change()

      assert [%{level: :expert}] = Profiles.get_profile!(profile.id).skills
    end

    test "removes a skill", %{conn: conn, profile: profile} do
      profile_skill = profile_skill_fixture(profile, Taxonomy.get_skill_by_name("PHP"))
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view |> element("#remove-skill-#{profile_skill.id}") |> render_click()

      refute has_element?(view, "#profile_skills-#{profile_skill.id}")
    end

    test "deletes the profile", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      {:ok, index, _html} =
        view |> element("#delete-profile") |> render_click() |> follow_redirect(conn)

      refute has_element?(index, "#profiles-#{profile.id}")
    end
  end
end
