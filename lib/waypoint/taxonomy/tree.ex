defmodule Waypoint.Taxonomy.Tree do
  @moduledoc """
  Pure functions over skills arranged by `parent_id`.

  Works on any map or struct with `:id`, `:name` and `:parent_id`, so the same
  code orders raw JSON entries on import and `Skill` structs for display.

  `new/1` indexes the nodes once for lookups such as `ancestors/2`.
  """

  defstruct by_id: %{}, children: %{}

  @type t :: %__MODULE__{by_id: %{integer() => map()}, children: %{integer() => [map()]}}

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

  @spec new([map()]) :: t()
  def new(nodes) do
    %__MODULE__{
      by_id: Map.new(nodes, &{&1.id, &1}),
      children: Enum.group_by(nodes, & &1.parent_id)
    }
  end

  @spec fetch(t(), integer()) :: {:ok, map()} | :error
  def fetch(%__MODULE__{by_id: by_id}, id), do: Map.fetch(by_id, id)

  @spec nodes(t()) :: [map()]
  def nodes(%__MODULE__{by_id: by_id}), do: Map.values(by_id)

  @doc "The chain of parents of a node, nearest first."
  @spec ancestors(t(), integer()) :: [map()]
  def ancestors(%__MODULE__{} = tree, id), do: climb(tree, id, MapSet.new([id]))

  @doc "Every node below a node, each with its distance: 1 for children, 2 for grandchildren."
  @spec descendants(t(), integer()) :: [{map(), pos_integer()}]
  def descendants(%__MODULE__{children: children} = tree, id) do
    descend(tree, Map.get(children, id, []), 1)
  end

  @doc "Nodes that share a parent with the given node. Roots have no siblings."
  @spec siblings(t(), integer()) :: [map()]
  def siblings(%__MODULE__{} = tree, id) do
    case fetch(tree, id) do
      {:ok, %{parent_id: nil}} ->
        []

      {:ok, %{parent_id: parent_id}} ->
        tree.children |> Map.get(parent_id, []) |> Enum.reject(&(&1.id == id))

      :error ->
        []
    end
  end

  defp climb(tree, id, seen) do
    with {:ok, %{parent_id: parent_id}} when not is_nil(parent_id) <- fetch(tree, id),
         false <- MapSet.member?(seen, parent_id),
         {:ok, parent} <- fetch(tree, parent_id) do
      [parent | climb(tree, parent_id, MapSet.put(seen, parent_id))]
    else
      _ -> []
    end
  end

  defp descend(_tree, [], _distance), do: []

  defp descend(tree, nodes, distance) do
    next = Enum.flat_map(nodes, &Map.get(tree.children, &1.id, []))
    Enum.map(nodes, &{&1, distance}) ++ descend(tree, next, distance + 1)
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
