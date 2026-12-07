defmodule WaypointWeb.ProfilePathLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths}

  setup do
    import_graph!()
    custom_skill_fixture(%{name: "Elixir"})
    %{profile: profile_fixture(%{goal_kind: :stack, goal: "Elixir"})}
  end

  test "builds a path from the gaps", %{conn: conn, profile: profile} do
    {:ok, _} = Gaps.suggest_targets(profile)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")
    assert has_element?(view, "#steps-empty")

    view |> element("#build-path") |> render_click()

    [first | _] = Paths.list_steps(profile)
    assert has_element?(view, "#steps-#{first.id}")
    assert has_element?(view, "#stat-steps", "3")
    assert has_element?(view, "#stat-finish")
  end

  test "explains when there is nothing to plan", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

    html = view |> element("#build-path") |> render_click()

    assert html =~ "No gaps to close"
    refute has_element?(view, "#path-summary")
  end

  test "is reachable from the profile tabs", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    assert has_element?(view, ~s(#profile-tabs a[href="/profiles/#{profile.id}/path"]))
  end
end
