defmodule Waypoint.Taxonomy.TreeTest do
  use ExUnit.Case, async: true

  alias Waypoint.Taxonomy.Tree

  defp node(id, name, parent_id \\ nil), do: %{id: id, name: name, parent_id: parent_id}

  describe "outline/1" do
    test "walks depth first with siblings sorted by name and records ancestors" do
      nodes = [
        node(3, "Next.js", 2),
        node(1, "JavaScript"),
        node(4, "React.js", 1),
        node(2, "Node.js", 1),
        node(5, "CSS")
      ]

      assert [
               %{id: 5, depth: 0, path: []},
               %{id: 1, depth: 0, path: []},
               %{id: 2, depth: 1, path: ["JavaScript"]},
               %{id: 3, depth: 2, path: ["JavaScript", "Node.js"]},
               %{id: 4, depth: 1, path: ["JavaScript"]}
             ] = Tree.outline(nodes)
    end

    test "leaves out nodes whose parent is missing" do
      assert [%{id: 1}] = Tree.outline([node(1, "SQL"), node(2, "Orphan", 99)])
    end
  end

  describe "parents_first/1" do
    test "puts every parent before its children" do
      nodes = [node(225, "Jira", 60), node(60, "Project Management")]

      assert {:ok, [%{id: 60}, %{id: 225}]} = Tree.parents_first(nodes)
    end

    test "reports nodes with a missing parent" do
      assert {:error, {:unreachable, [2]}} =
               Tree.parents_first([node(1, "SQL"), node(2, "Orphan", 99)])
    end

    test "reports nodes in a cycle" do
      nodes = [node(1, "Root"), node(2, "A", 3), node(3, "B", 2), node(4, "Self", 4)]

      assert {:error, {:unreachable, [2, 3, 4]}} = Tree.parents_first(nodes)
    end
  end
end
