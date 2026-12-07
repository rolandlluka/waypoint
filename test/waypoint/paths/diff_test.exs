defmodule Waypoint.Paths.DiffTest do
  use ExUnit.Case, async: true

  alias Waypoint.Paths.Diff

  @today ~D[2026-12-10]

  defp step(skill_id, level, minutes \\ 20) do
    %{skill: %{id: skill_id, name: "Skill #{skill_id}"}, level: level, minutes: minutes}
  end

  test "the same steps are unchanged" do
    steps = [step(1, :aware), step(1, :beginner)]

    diff = Diff.compare(steps, steps, 20, @today)

    assert %Diff{added: [], removed: [], kept: 2, reordered?: false} = diff
    assert Diff.unchanged?(diff)
  end

  test "reports added and dropped steps and how time and finish move" do
    current = [step(1, :aware), step(2, :aware)]
    planned = [step(1, :aware), step(3, :aware, 60)]

    assert %Diff{
             added: [%{skill: %{id: 3}}],
             removed: [%{skill: %{id: 2}}],
             kept: 1,
             minutes_before: 40,
             minutes_after: 80,
             finish_before: ~D[2026-12-11],
             finish_after: ~D[2026-12-13]
           } = Diff.compare(current, planned, 20, @today)
  end

  test "notices a new order of the same steps" do
    current = [step(1, :aware), step(2, :aware)]
    planned = [step(2, :aware), step(1, :aware)]

    diff = Diff.compare(current, planned, 20, @today)

    assert diff.reordered?
    refute Diff.unchanged?(diff)
  end

  test "notices new estimates for the same steps" do
    refute Diff.unchanged?(Diff.compare([step(1, :aware, 40)], [step(1, :aware, 30)], 20, @today))
  end
end
