defmodule Waypoint.DemoTest do
  use Waypoint.DataCase

  import Waypoint.TaxonomyFixtures

  alias Waypoint.{Demo, Paths}
  alias Waypoint.Paths.Progress

  test "creates Sam five days into a path, with the first milestone done and its skill raised" do
    import_graph!()
    custom_skill_fixture(%{name: "Elixir"})

    {:ok, sam} = Demo.ensure_profile(today: ~D[2026-12-10])

    assert length(sam.skills) == 10
    assert Enum.any?(sam.skills, &(&1.skill.name == "Elixir" and &1.level == :aware))
    assert [%{completed_at: %DateTime{}} | rest] = Paths.list_steps(sam)
    assert rest != [] and Enum.all?(rest, &is_nil(&1.completed_at))

    assert %Progress{done_count: 1} =
             Paths.progress(sam, Paths.list_steps(sam), today: ~D[2026-12-10])

    assert {:ok, %{id: id}} = Demo.ensure_profile()
    assert id == sam.id
  end

  test "still creates Sam when the graph has nothing to plan from" do
    assert {:ok, sam} = Demo.ensure_profile()

    assert sam.skills == []
    refute Paths.has_path?(sam)
  end
end
