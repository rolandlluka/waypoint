defmodule Waypoint.Gaps.AnalysisTest do
  use ExUnit.Case, async: true

  alias Waypoint.Gaps.{Analysis, Gap}
  alias Waypoint.Taxonomy.Tree

  @skills [
    {1, "JavaScript", nil},
    {2, "Vue.js", 1},
    {3, "React.js", 1},
    {4, "SQL", nil},
    {5, "MySQL", 4},
    {6, "PostgreSQL", 4},
    {7, "Elixir", nil}
  ]

  setup do
    skills = for {id, name, parent_id} <- @skills, do: %{id: id, name: name, parent_id: parent_id}
    %{tree: Tree.new(skills), skills: Map.new(skills, &{&1.name, &1})}
  end

  defp target(skills, name, level),
    do: %{id: skills[name].id * 100, skill: skills[name], level: level, origin: :goal}

  defp known(skills, name, level), do: %{skill_id: skills[name].id, level: level}

  test "a skill the profile lacks is missing", %{tree: tree, skills: skills} do
    assert [%Gap{status: :missing, current: nil, credit: nil}] =
             Analysis.analyze([target(skills, "Elixir", :working)], [], tree)
  end

  test "a lower level is partial and a high enough level is met", %{tree: tree, skills: skills} do
    targets = [target(skills, "Elixir", :advanced), target(skills, "JavaScript", :working)]
    profile = [known(skills, "Elixir", :beginner), known(skills, "JavaScript", :expert)]

    assert [
             %Gap{skill: %{name: "Elixir"}, status: :partial},
             %Gap{skill: %{name: "JavaScript"}, status: :met}
           ] = Analysis.analyze(targets, profile, tree)
  end

  test "a known child skill covers its parent up to working", %{tree: tree, skills: skills} do
    profile = [known(skills, "MySQL", :expert)]

    assert [%Gap{status: :met, credit: {:working, %{name: "MySQL"}}}] =
             Analysis.analyze([target(skills, "SQL", :working)], profile, tree)

    assert [%Gap{status: :partial}] =
             Analysis.analyze([target(skills, "SQL", :advanced)], profile, tree)
  end

  test "a known sibling is noted as transfer", %{tree: tree, skills: skills} do
    profile = [known(skills, "Vue.js", :working), known(skills, "MySQL", :beginner)]

    assert [%Gap{status: :missing, transfer_from: [%{name: "Vue.js"}]}] =
             Analysis.analyze([target(skills, "React.js", :working)], profile, tree)

    assert [%Gap{transfer_from: []}] =
             Analysis.analyze([target(skills, "PostgreSQL", :working)], profile, tree)
  end

  test "gaps are ordered missing, partial, met, then by graph order", %{
    tree: tree,
    skills: skills
  } do
    targets = [
      target(skills, "SQL", :working),
      target(skills, "React.js", :working),
      target(skills, "Elixir", :working),
      target(skills, "JavaScript", :working)
    ]

    profile = [known(skills, "SQL", :working), known(skills, "Elixir", :beginner)]

    assert ["JavaScript", "React.js", "Elixir", "SQL"] =
             targets |> Analysis.analyze(profile, tree) |> Enum.map(& &1.skill.name)
  end

  test "summary/1 counts by status", %{tree: tree, skills: skills} do
    gaps = Analysis.analyze([target(skills, "Elixir", :working)], [], tree)
    assert Analysis.summary(gaps) == %{missing: 1, partial: 0, met: 0}
  end

  test "levels_to_go/1 uses the better of own level and credit" do
    gap = %Gap{id: 1, skill: %{}, target: :advanced, status: :partial, current: :beginner}
    assert Gap.levels_to_go(gap) == 2
    assert Gap.levels_to_go(%{gap | credit: {:working, %{}}}) == 1
  end
end
