defmodule Waypoint.Paths.PlannerTest do
  use ExUnit.Case, async: true

  alias Waypoint.Gaps.Gap
  alias Waypoint.Paths.Planner

  defp skill(id, name, parent_id \\ nil), do: %{id: id, name: name, parent_id: parent_id}

  defp gap(skill, target, opts \\ []) do
    struct!(
      Gap,
      Keyword.merge([id: skill.id, skill: skill, target: target, status: :missing], opts)
    )
  end

  defp summary(steps), do: Enum.map(steps, &{&1.skill.name, &1.level})

  test "climbs one level per step from where the profile is" do
    elixir = skill(1, "Elixir")

    assert [{"Elixir", :aware}, {"Elixir", :beginner}, {"Elixir", :working}] =
             summary(Planner.plan([gap(elixir, :working)]))

    assert [{"Elixir", :working}] =
             summary(Planner.plan([gap(elixir, :working, current: :beginner, status: :partial)]))
  end

  test "starts above what a known child skill already covers" do
    sql = skill(1, "SQL")
    gap = gap(sql, :advanced, credit: {:working, skill(2, "MySQL", 1)}, status: :partial)

    assert [%{level: :advanced, note: "MySQL already covers the basics"}] = Planner.plan([gap])
  end

  test "skips gaps that are met" do
    assert Planner.plan([gap(skill(1, "Git"), :working, current: :expert, status: :met)]) == []
  end

  test "keeps a child one level behind its parent and spreads out over the basics" do
    elixir = skill(1, "Elixir")
    phoenix = skill(2, "Phoenix", 1)
    sql = skill(3, "SQL")

    steps = Planner.plan([gap(elixir, :working), gap(phoenix, :working), gap(sql, :beginner)])

    assert summary(steps) == [
             {"Elixir", :aware},
             {"SQL", :aware},
             {"Elixir", :beginner},
             {"Phoenix", :aware},
             {"SQL", :beginner},
             {"Elixir", :working},
             {"Phoenix", :beginner},
             {"Phoenix", :working}
           ]
  end

  test "a child below a parent with a low target waits only for that target" do
    elixir = skill(1, "Elixir")
    phoenix = skill(2, "Phoenix", 1)

    steps = Planner.plan([gap(elixir, :aware), gap(phoenix, :beginner)])

    assert summary(steps) == [{"Elixir", :aware}, {"Phoenix", :aware}, {"Phoenix", :beginner}]
  end

  test "estimates shrink with experience and known siblings" do
    react = skill(2, "React.js", 1)
    vue = skill(3, "Vue.js", 1)

    [junior] = Planner.plan([gap(react, :aware)], years_experience: 0)
    [senior] = Planner.plan([gap(react, :aware)], years_experience: 6)
    [transfer] = Planner.plan([gap(react, :aware, transfer_from: [vue])], years_experience: 6)

    assert junior.minutes == 60
    assert senior.minutes == 40
    assert transfer.minutes == 30
    assert transfer.note == "Builds on Vue.js"
  end

  test "experience_factor/1 by years" do
    assert Planner.experience_factor(0) == 1.0
    assert Planner.experience_factor(3) == 0.85
    assert Planner.experience_factor(10) == 0.7
  end
end
