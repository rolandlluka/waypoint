defmodule WaypointWeb.ProfileGapsLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.ClaudeStubs
  import Waypoint.ProfilesFixtures
  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Gaps, Paths, Profiles, Taxonomy}

  setup do
    import_graph!()
    elixir = custom_skill_fixture(%{name: "Elixir"})
    profile = profile_fixture(%{goal_kind: :stack, goal: "Backend developer on an Elixir team"})
    profile_skill_fixture(profile, Taxonomy.get_skill_by_name("MySQL"), %{level: :advanced})

    %{profile: profile, elixir: elixir}
  end

  test "starts empty and adds the skills Claude reads in the goal", %{
    conn: conn,
    profile: profile
  } do
    stub_claude_json(%{
      "targets" => [
        %{"skill" => "Elixir", "level" => "working", "reason" => "The team writes Elixir."},
        %{"skill" => "SQL", "level" => "working", "reason" => "MySQL already covers it."}
      ]
    })

    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")
    assert has_element?(view, "#gaps-empty")

    view |> element("#read-goal") |> render_click()
    render_async(view)

    sql = Gaps.list_targets(profile) |> Enum.find(&(&1.skill.name == "SQL"))
    assert has_element?(view, "#goal-reading", "added 2 skills")
    assert has_element?(view, "#reason-#{sql.id}", "MySQL already covers it.")
    assert has_element?(view, "#credit-#{sql.id}")
  end

  @tag :capture_log
  test "falls back to matching the goal when Claude is down", %{conn: conn, profile: profile} do
    stub_claude_status(529)
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    view |> element("#read-goal") |> render_click()
    render_async(view)

    sql = Gaps.list_targets(profile) |> Enum.find(&(&1.skill.name == "SQL"))
    assert has_element?(view, "#goal-reading", "the service is down")
    assert has_element?(view, "#goal-reading-fallback", "added 5 skills")
    assert has_element?(view, "#gaps-#{sql.id}")
    refute has_element?(view, "#reason-#{sql.id}")
    assert has_element?(view, "#summary-missing", "4")
  end

  test "adds a target by hand", %{conn: conn, profile: profile, elixir: elixir} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    pick_skill(view, "target-picker", elixir)

    view
    |> form("#add-target-form", goal_skill: %{level: "advanced"})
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

  test "shows the setup steps until there is a path, then the tabs", %{
    conn: conn,
    profile: profile,
    elixir: elixir
  } do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")
    assert has_element?(view, ~s(#setup-step-targets[aria-current="step"]))
    refute has_element?(view, "#profile-tabs")

    {:ok, _} = Gaps.add_target(profile, %{skill_id: elixir.id, level: :beginner})
    {:ok, _} = Paths.build_path(Profiles.get_profile!(profile.id))
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

    assert has_element?(view, ~s(#profile-tabs a[href="/profiles/#{profile.id}/gaps"]))
    refute has_element?(view, "#setup-steps")
  end

  test "Build my path waits for a skill to learn", %{conn: conn, profile: profile} do
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    assert has_element?(view, "#build-my-path[disabled]")
    assert has_element?(view, "#setup-next", "Add a skill to learn above")
    refute has_element?(view, "#goal-covered")
  end

  test "a goal the learner already meets offers to aim higher or change the goal", %{
    conn: conn,
    profile: profile
  } do
    mysql = Taxonomy.get_skill_by_name("MySQL")
    {:ok, target} = Gaps.add_target(profile, %{skill_id: mysql.id, level: :working})
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gaps")

    assert has_element?(view, "#goal-covered", "You already cover this goal")
    assert has_element?(view, ~s(#choose-another-goal[href="/profiles/#{profile.id}/edit"]))
    refute has_element?(view, "#setup-next")

    view |> element("#raise-targets") |> render_click()

    assert Gaps.get_target!(profile, target.id).level == :expert
    refute has_element?(view, "#goal-covered")
    refute has_element?(view, "#build-my-path[disabled]")
  end
end
