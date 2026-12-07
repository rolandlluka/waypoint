defmodule Waypoint.Paths.ProgressTest do
  use ExUnit.Case, async: true

  alias Waypoint.Paths.{LearningStep, Progress}

  @today ~D[2026-12-10]

  defp step(id, minutes, done? \\ false) do
    %LearningStep{
      id: id,
      position: id,
      minutes: minutes,
      completed_at: if(done?, do: ~U[2026-12-08 08:00:00Z])
    }
  end

  test "an empty path" do
    assert %Progress{status: :empty, next_step: nil, total_count: 0} =
             Progress.check([], nil, 20, @today)
  end

  test "counts what is done and picks the first open step as next" do
    steps = [step(1, 40, true), step(2, 60), step(3, 20)]

    progress = Progress.check(steps, ~D[2026-12-13], 20, @today)

    assert %Progress{done_count: 1, total_count: 3, done_minutes: 40, total_minutes: 120} =
             progress

    assert progress.next_step.id == 2
    assert Progress.percent(progress) == 33
  end

  test "is on track when the projected finish matches the plan" do
    steps = [step(1, 40), step(2, 20)]

    assert %Progress{status: :on_track, days_behind: 0, projected_finish: ~D[2026-12-12]} =
             Progress.check(steps, ~D[2026-12-12], 20, @today)
  end

  test "each missed day moves the projected finish and counts as behind" do
    steps = [step(1, 40), step(2, 20)]
    planned_when_built_two_days_ago = ~D[2026-12-10]

    assert %Progress{status: :behind, days_behind: 2} =
             Progress.check(steps, planned_when_built_two_days_ago, 20, @today)
  end

  test "studying ahead of the plan counts as ahead" do
    steps = [step(1, 40, true), step(2, 20)]

    assert %Progress{status: :ahead, days_behind: -2} =
             Progress.check(steps, ~D[2026-12-12], 20, @today)
  end

  test "a finished path is done" do
    assert %Progress{status: :done, next_step: nil, projected_finish: nil} =
             Progress.check([step(1, 40, true)], ~D[2026-12-12], 20, @today)
  end
end
