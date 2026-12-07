defmodule WaypointWeb.GuidedSetupTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ClaudeStubs
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Profiles, Taxonomy}

  setup do
    import_graph!()
    custom_skill_fixture(%{name: "Elixir"})
    :ok
  end

  test "the home page starts a path or opens the demo", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, ~s(#create-path[href="/profiles/new"]))
    assert has_element?(view, ~s(#try-demo[href="/demo"]))
    refute has_element?(view, "#open-profiles")
  end

  @tag :capture_log
  test "a new profile reaches its first session while Claude is down", %{conn: conn} do
    stub_claude_status(529)
    {:ok, view, _html} = live(conn, ~p"/profiles/new")
    assert has_element?(view, ~s(#setup-step-goal[aria-current="step"]))

    {:ok, skills, _html} =
      view
      |> form("#profile-form",
        profile: %{
          name: "Ana",
          years_experience: 3,
          goal_kind: "stack",
          goal: "Elixir developer",
          daily_minutes: 30
        }
      )
      |> render_submit()
      |> follow_redirect(conn)

    assert has_element?(skills, ~s(#setup-step-skills[aria-current="step"]))
    refute has_element?(skills, "#profile-tabs")

    mysql = Taxonomy.get_skill_by_name("MySQL")

    pick_skill(skills, "skill-picker", mysql)

    skills
    |> form("#add-skill-form", profile_skill: %{level: "advanced"})
    |> render_submit()

    {:ok, review, _html} =
      skills |> element("#continue-setup") |> render_click() |> follow_redirect(conn)

    render_async(review)

    assert has_element?(review, "#goal-reading-fallback")
    assert has_element?(review, ~s(#setup-step-targets[aria-current="step"]))
    refute has_element?(review, "#build-my-path[disabled]")

    {:ok, today, _html} =
      review |> element("#build-my-path") |> render_click() |> follow_redirect(conn)

    assert has_element?(today, "#session-minutes", "30 min")
    assert has_element?(today, "#complete-session")
  end

  test "Try the demo opens Sam's Today page and creates Sam only once", %{conn: conn} do
    conn = get(conn, ~p"/demo")
    sam = Profiles.get_profile_by_name("Sam (demo)")
    assert redirected_to(conn) == ~p"/profiles/#{sam}/today"

    assert build_conn() |> get(~p"/demo") |> redirected_to() == ~p"/profiles/#{sam}/today"
    assert [_sam] = Profiles.list_profiles()

    {:ok, home, _html} = live(build_conn(), ~p"/")
    assert has_element?(home, "#open-profiles")
  end
end
