defmodule WaypointWeb.ProfilePathLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles, Taxonomy}

  setup do
    import_graph!()
    custom_skill_fixture(%{name: "Elixir"})
    profile = profile_fixture(%{goal_kind: :stack, goal: "Elixir"})
    {:ok, _} = Gaps.suggest_targets(profile)

    %{profile: profile}
  end

  test "builds a path and shows what is next", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")
    assert has_element?(view, "#steps-empty")
    refute has_element?(view, "#progress")

    view |> element("#build-path") |> render_click()

    [first | _] = Paths.list_steps(profile)
    assert has_element?(view, "#steps-#{first.id}")
    assert has_element?(view, "#progress")
    assert has_element?(view, "#path-status", "On track")
    assert has_element?(view, "#up-next", "Elixir to Aware")
  end

  test "marks the next step done and moves on", %{conn: conn, profile: profile} do
    {:ok, %{steps: [first, second | _]}} = Paths.build_path(Profiles.get_profile!(profile.id))
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

    view |> element("#complete-next") |> render_click()

    assert has_element?(view, "#progress", "1 of 3 steps done")
    assert has_element?(view, "#up-next", "Elixir to Beginner")
    assert has_element?(view, ~s(#toggle-step-#{first.id}[aria-label="Mark as not done"]))
    assert has_element?(view, ~s(#toggle-step-#{second.id}[aria-label="Mark as done"]))
  end

  test "reopens a finished step", %{conn: conn, profile: profile} do
    {:ok, %{steps: [first | _]}} = Paths.build_path(Profiles.get_profile!(profile.id))
    {:ok, _} = Paths.complete_step(profile, first)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

    view |> element("#toggle-step-#{first.id}") |> render_click()

    assert has_element?(view, "#progress", "0 of 3 steps done")
  end

  test "shows days behind after missed days", %{conn: conn, profile: profile} do
    {:ok, _} =
      Paths.build_path(Profiles.get_profile!(profile.id), today: Date.add(Date.utc_today(), -4))

    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

    assert has_element?(view, "#path-status", "4 days behind")
    assert has_element?(view, "#finish-dates", "planned")
  end

  test "warns when the goal changed and shows what the rebuild changed", %{
    conn: conn,
    profile: profile
  } do
    {:ok, _} = Paths.build_path(Profiles.get_profile!(profile.id))
    git = Taxonomy.get_skill_by_name("Git")
    {:ok, _} = Gaps.add_target(profile, %{skill_id: git.id, level: :aware})

    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")
    assert has_element?(view, "#path-outdated", "Git to Aware")

    view |> element("#build-path") |> render_click()

    refute has_element?(view, "#path-outdated")
    assert has_element?(view, "#path-changes", "Adds 1 step")

    view |> element("#dismiss-changes") |> render_click()
    refute has_element?(view, "#path-changes")
  end

  test "explains when there is nothing to plan", %{conn: conn, profile: profile} do
    for target <- Gaps.list_targets(profile), do: Gaps.remove_target(target)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

    html = view |> element("#build-path") |> render_click()

    assert html =~ "No gaps to close"
  end
end
