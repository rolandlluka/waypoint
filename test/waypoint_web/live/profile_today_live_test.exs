defmodule WaypointWeb.ProfileTodayLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles}

  setup do
    import_graph!()
    custom_skill_fixture(%{name: "Elixir"})
    profile = profile_fixture(%{goal_kind: :stack, goal: "Elixir", daily_minutes: 20})
    {:ok, _} = Gaps.suggest_targets(profile)

    %{profile: Profiles.get_profile!(profile.id)}
  end

  defp build_path(profile) do
    {:ok, %{steps: steps}} = Paths.build_path(profile)
    steps
  end

  test "asks for a path when there is none", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    assert has_element?(view, "#today-empty")
    refute has_element?(view, "#session")
  end

  test "shows today's session with a clear finish line", %{conn: conn, profile: profile} do
    [first | _] = build_path(profile)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    assert has_element?(view, "#today-summary", "20 min per day")
    assert has_element?(view, "#session-minutes", "20 min")
    assert has_element?(view, "#session-milestone", "session 1 of 2")
    assert has_element?(view, "#session-title", "Elixir")
    assert has_element?(view, "#session-done-when")
    assert has_element?(view, "#complete-session")
    assert has_element?(view, "#roadmap-count", "0 of 3 milestones complete")
    assert has_element?(view, "#milestone-#{first.id}", "Up now")
  end

  test "marking a session done records progress, and undo takes it back", %{
    conn: conn,
    profile: profile
  } do
    [first | _] = build_path(profile)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    view |> element("#complete-session") |> render_click()

    assert has_element?(view, "#done-today", "20 minutes")
    assert has_element?(view, "#next-session", "20 min")
    assert has_element?(view, "#milestone-#{first.id}", "In progress · 1 of 2 sessions")
    refute has_element?(view, "#complete-session")

    view |> element("#undo-session") |> render_click()

    assert has_element?(view, "#session-milestone", "session 1 of 2")
    assert has_element?(view, "#milestone-#{first.id}", "Up now")
  end

  test "finishing a milestone's last session raises the skill", %{conn: conn, profile: profile} do
    [first | _] = build_path(profile)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    view |> element("#complete-session") |> render_click()
    view |> element("#keep-going") |> render_click()

    assert has_element?(view, "#session-milestone", "session 2 of 2")

    view |> element("#complete-session") |> render_click()

    assert has_element?(view, "#milestone-done", "Elixir is now Aware")
    assert has_element?(view, "#roadmap-count", "1 of 3 milestones complete")
    assert has_element?(view, "#milestone-#{first.id}", "Complete")
    assert [%{level: :aware}] = Profiles.get_profile!(profile.id).skills
  end

  test "the session that finishes the path can still be undone", %{conn: conn, profile: profile} do
    {:ok, profile} = Profiles.update_profile(profile, %{daily_minutes: 480})
    {last, earlier} = profile |> build_path() |> List.pop_at(-1)
    for step <- earlier, do: {:ok, _} = Paths.complete_step(profile, step)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    assert has_element?(view, "#session-milestone", "session 1 of 1")
    view |> element("#complete-session") |> render_click()

    assert has_element?(view, "#path-complete")
    assert has_element?(view, "#milestone-done")

    view |> element("#undo-session") |> render_click()

    refute has_element?(view, "#path-complete")
    assert has_element?(view, "#milestone-#{last.id}", "Up now")
  end

  test "a finished path says so", %{conn: conn, profile: profile} do
    for step <- build_path(profile), do: {:ok, _} = Paths.complete_step(profile, step)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/today")

    assert has_element?(view, "#path-complete")
    refute has_element?(view, "#session")
  end

  test "the profile list opens Today once a path exists", %{conn: conn, profile: profile} do
    build_path(profile)
    {:ok, view, _html} = live(conn, ~p"/profiles")

    assert has_element?(view, ~s(#profiles a[href="/profiles/#{profile.id}/today"]))
  end
end
