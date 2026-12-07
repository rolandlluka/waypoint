defmodule WaypointWeb.SkillLiveTest do
  use WaypointWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Waypoint.TaxonomyFixtures

  alias Waypoint.Taxonomy

  setup do
    import_graph!()
    :ok
  end

  test "lists the skill graph", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/skills")

    assert has_element?(view, "#skills-225")
    assert has_element?(view, "#custom-skill-form")
  end

  test "filters skills by search", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/skills")

    view |> form("#skill-search", %{q: "next"}) |> render_change()

    assert has_element?(view, "#skills-113")
    refute has_element?(view, "#skills-225")
  end

  test "adds a custom skill", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/skills")

    view
    |> form("#custom-skill-form", skill: %{name: "Elixir"})
    |> render_submit()

    elixir = Taxonomy.get_skill_by_name("Elixir")
    assert has_element?(view, "#skills-#{elixir.id}")
    assert has_element?(view, "#delete-skill-#{elixir.id}")
  end

  test "shows an error for a duplicate name", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/skills")

    html =
      view
      |> form("#custom-skill-form", skill: %{name: "JavaScript"})
      |> render_submit()

    assert html =~ "already exists in the skill graph"
  end

  test "removes a custom skill", %{conn: conn} do
    skill = custom_skill_fixture(%{name: "Elixir"})
    {:ok, view, _html} = live(conn, ~p"/skills")

    view |> element("#delete-skill-#{skill.id}") |> render_click()

    refute has_element?(view, "#skills-#{skill.id}")
  end

  test "has no delete button for starter kit skills", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/skills")

    refute has_element?(view, "#delete-skill-225")
  end
end
