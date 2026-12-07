defmodule Waypoint.TaxonomyFixtures do
  @moduledoc """
  Helpers for creating skills in tests.
  """

  alias Waypoint.Taxonomy

  def graph_path, do: Application.app_dir(:waypoint, "priv/repo/skills.json")

  def import_graph! do
    {:ok, count} = Taxonomy.import_graph(graph_path())
    count
  end

  def custom_skill_fixture(attrs \\ %{}) do
    {:ok, skill} =
      attrs
      |> Enum.into(%{name: "Skill #{System.unique_integer([:positive])}"})
      |> Taxonomy.create_custom_skill()

    skill
  end
end
