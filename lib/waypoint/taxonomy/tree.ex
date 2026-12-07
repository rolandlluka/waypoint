defmodule Waypoint.Taxonomy.Tree do
  @moduledoc """
  Pure functions over skills arranged by `parent_id`.

  Works on any map or struct with `:id`, `:name` and `:parent_id`, so the same
  code orders raw JSON entries on import and `Skill` structs for display.
  """

  @type entry :: %{
          id: integer(),
          skill: map(),
          depth: non_neg_integer(),
          path: [String.t()]
        }

  @doc """
  Flattens the forest depth first, siblings sorted by name.

  Each entry carries its depth and the names of its ancestors, root first.
  Nodes whose parent is missing, or that sit in a cycle, are left out.
  """
  @spec outline([map()]) :: [entry()]
  def outline(skills) do
    children = Enum.group_by(skills, & &1.parent_id)
    walk(Map.get(children, nil, []), children, [])
  end

  @doc """
  Orders nodes so every parent comes before its children.

  Returns `{:error, {:unreachable, ids}}` when some nodes cannot be reached
  from a root because their parent is missing or they form a cycle.
  """
  @spec parents_first([map()]) :: {:ok, [map()]} | {:error, {:unreachable, [integer()]}}
  def parents_first(nodes) do
    ordered = nodes |> outline() |> Enum.map(& &1.skill)
    reached = MapSet.new(ordered, & &1.id)

    case Enum.reject(nodes, &MapSet.member?(reached, &1.id)) do
      [] -> {:ok, ordered}
      unreachable -> {:error, {:unreachable, unreachable |> Enum.map(& &1.id) |> Enum.sort()}}
    end
  end

  defp walk(nodes, children, path) do
    nodes
    |> Enum.sort_by(&String.downcase(&1.name))
    |> Enum.flat_map(fn node ->
      entry = %{id: node.id, skill: node, depth: length(path), path: Enum.reverse(path)}
      [entry | walk(Map.get(children, node.id, []), children, [node.name | path])]
    end)
  end
end
