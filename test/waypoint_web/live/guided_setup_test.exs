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

  test "the start page asks for a goal and offers the demo", %{conn: conn} do
    php = Taxonomy.get_skill_by_name("PHP")
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#start-form")
    assert has_element?(view, ~s(#known-#{php.id}[aria-pressed="false"]))
    assert has_element?(view, ~s(#try-demo[href="/demo"]))
    refute has_element?(view, "#open-profiles")
  end

  test "picks the skills you already use, and the route follows", %{conn: conn} do
    php = Taxonomy.get_skill_by_name("PHP")
    mysql = Taxonomy.get_skill_by_name("MySQL")
    {:ok, view, _html} = live(conn, ~p"/")

    view |> element("#known-#{php.id}") |> render_click()
    pick_skill(view, "known-picker", mysql)

    assert has_element?(view, ~s(#known-#{mysql.id}[aria-pressed="true"]))
    assert has_element?(view, "#route-start", "PHP · MySQL")
    refute has_element?(view, "#known-picker-search[value=MySQL]")

    view |> element("#known-#{php.id}") |> render_click()
    assert has_element?(view, ~s(#known-#{php.id}[aria-pressed="false"]))
    assert has_element?(view, "#route-start", "MySQL")

    view |> element("#example-1") |> render_click()
    assert has_element?(view, "#route-goal", "Build a reporting API in Python")
    assert has_element?(view, "#goal-kind-project input[checked]")
  end

  test "adds a skill missing from the graph without losing the draft", %{conn: conn} do
    php = Taxonomy.get_skill_by_name("PHP")
    {:ok, view, _html} = live(conn, ~p"/")

    view |> form("#start-form", profile: %{goal: "Elm frontend developer"}) |> render_change()
    view |> element("#known-#{php.id}") |> render_click()
    view |> element("#known-picker-search") |> render_change(%{"skill_search" => " Elm "})
    view |> element("#known-picker-create") |> render_click()

    elm = Taxonomy.get_skill_by_name("Elm")
    assert elm.source == :custom
    assert has_element?(view, ~s(#known-#{elm.id}[aria-pressed="true"]))
    assert has_element?(view, "#route-start", "PHP · Elm")
    assert has_element?(view, "#route-goal", "Elm frontend developer")

    view |> element("#known-picker-search") |> render_change(%{"skill_search" => "elm"})
    view |> element("#known-picker-create") |> render_click()
    assert has_element?(view, "#known-picker-notice", "“elm” is already on your list.")
  end

  test "asks for a goal before it saves anything", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    view |> form("#start-form", profile: %{goal: ""}) |> render_submit()

    assert has_element?(view, "#start-form", "can't be blank")
    assert Profiles.list_profiles() == []
  end

  @tag :capture_log
  test "a path starts on one screen and reaches its first session while Claude is down", %{
    conn: conn
  } do
    stub_claude_status(529)
    mysql = Taxonomy.get_skill_by_name("MySQL")
    {:ok, view, _html} = live(conn, ~p"/")

    pick_skill(view, "known-picker", mysql)
    view |> element("#show-details") |> render_click()

    {:ok, review, _html} =
      view
      |> form("#start-form",
        profile: %{
          goal: "Elixir developer",
          goal_kind: "stack",
          daily_minutes: "30",
          years_experience: "3",
          name: "Ana"
        }
      )
      |> render_submit()
      |> follow_redirect(conn)

    render_async(review)

    assert [%{name: "Ana", skills: [%{level: :working, skill: %{name: "MySQL"}}]}] =
             Profiles.list_profiles() |> Enum.map(&Profiles.get_profile!(&1.id))

    assert has_element?(review, "#goal-reading-fallback")
    assert has_element?(review, ~s(#setup-step-targets[aria-current="step"]))
    refute has_element?(review, "#build-my-path[disabled]")

    {:ok, today, _html} =
      review |> element("#build-my-path") |> render_click() |> follow_redirect(conn)

    assert has_element?(today, "#session-minutes", "30 min")
    assert has_element?(today, "#complete-session")
  end

  test "names the path when no name is given", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    view
    |> form("#start-form", profile: %{goal: "Elixir developer"})
    |> render_submit()

    assert [%{name: "My path", goal_kind: :stack, daily_minutes: 30}] = Profiles.list_profiles()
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
