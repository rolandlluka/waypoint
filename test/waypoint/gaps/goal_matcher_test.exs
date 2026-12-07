defmodule Waypoint.Gaps.GoalMatcherTest do
  use ExUnit.Case, async: true

  alias Waypoint.Gaps.GoalMatcher
  alias Waypoint.Taxonomy.Tree

  @skills [
    {1, "JavaScript", nil},
    {2, "Node.js", 1},
    {3, "Next.js", 2},
    {4, "React.js", 1},
    {5, "Java", nil},
    {6, "Elixir", nil},
    {7, "Phoenix", 6},
    {8, "Phoenix LiveView", 7},
    {9, "SQL", nil},
    {10, "MySQL", 9},
    {11, "REST API", nil},
    {12, "Docker", nil},
    {13, "Git", nil},
    {14, "React Native", 1}
  ]

  setup do
    tree =
      Tree.new(
        for {id, name, parent_id} <- @skills, do: %{id: id, name: name, parent_id: parent_id}
      )

    %{tree: tree}
  end

  defp targets(kind, goal, tree) do
    for %{skill: skill, level: level} <- GoalMatcher.targets(kind, goal, tree),
        into: %{},
        do: {skill.name, level}
  end

  test "named skills bring their ancestors", %{tree: tree} do
    assert targets(:project, "Ship a Next.js storefront", tree) == %{
             "Next.js" => :working,
             "Node.js" => :working,
             "JavaScript" => :working
           }
  end

  test "a new stack brings its subtree, deeper parts at beginner level", %{tree: tree} do
    assert targets(:stack, "Elixir", tree) == %{
             "Elixir" => :working,
             "Phoenix" => :working,
             "Phoenix LiveView" => :beginner
           }
  end

  test "the highest level wins when a skill is reached twice", %{tree: tree} do
    assert %{"Phoenix LiveView" => :working} = targets(:stack, "Elixir and Phoenix", tree)
  end

  test "role words add the skills the role needs", %{tree: tree} do
    assert targets(:role, "Backend engineer", tree) == %{
             "REST API" => :working,
             "SQL" => :working,
             "Docker" => :working,
             "Git" => :working
           }
  end

  test "aliases and case are understood", %{tree: tree} do
    assert %{"React.js" => :working} = targets(:role, "REACT developer", tree)
  end

  test "matches whole words and prefers the longest phrase", %{tree: tree} do
    assert Map.keys(targets(:role, "JavaScript and React Native", tree)) |> Enum.sort() ==
             ["JavaScript", "React Native"]
  end

  test "a goal naming nothing in the graph has no targets", %{tree: tree} do
    assert GoalMatcher.targets(:role, "Become a better teammate", tree) == []
  end
end
