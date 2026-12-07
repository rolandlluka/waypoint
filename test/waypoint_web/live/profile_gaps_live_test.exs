defmodule WaypointWeb.ProfileGapsLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Taxonomy}

  setup do
    import_graph!()
    elixir = custom_skill_fixture(%{name: "Elixir"})
    profile = profile_fixture(%{goal_kind: :stack, goal: "Backend developer on an Elixir team"})
    profile_skill_fixture(profile, Taxonomy.get_skill_by_name("MySQL"), %{level: :advanced})

    %{profile: profile, elixir: elixir}
  end

  test "starts empty and finds skills in the goal", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")
    assert has_element?(view, "#gaps-empty")

    view |> element("#suggest-targets") |> render_click()

    sql = Gaps.list_targets(profile) |> Enum.find(&(&1.skill.name == "SQL"))
    assert has_element?(view, "#gaps-#{sql.id}")
    assert has_element?(view, "#credit-#{sql.id}")
    assert has_element?(view, "#summary-missing", "4")
  end

  test "adds a target by hand", %{conn: conn, profile: profile, elixir: elixir} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    view
    |> form("#add-target-form", goal_skill: %{skill_id: elixir.id, level: "advanced"})
    |> render_submit()

    [target] = Gaps.list_targets(profile)
    assert target.level == :advanced
    assert has_element?(view, "#gaps-#{target.id}")
  end

  test "changes a target level and removes a target", %{
    conn: conn,
    profile: profile,
    elixir: elixir
  } do
    {:ok, target} = Gaps.add_target(profile, %{skill_id: elixir.id, level: :working})
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    view |> form("#target-level-form-#{target.id}", %{level: "expert"}) |> render_change()
    assert [%{level: :expert}] = Gaps.list_targets(profile)

    view |> element("#remove-target-#{target.id}") |> render_click()
    refute has_element?(view, "#gaps-#{target.id}")
  end

  test "is reachable from the profile tabs", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

    assert has_element?(view, ~s(#profile-tabs a[href="/profiles/#{profile.id}/gaps"]))
  end
end
