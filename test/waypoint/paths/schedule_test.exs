defmodule Waypoint.Paths.ScheduleTest do
  use ExUnit.Case, async: true

  alias Waypoint.Paths.Schedule

  test "gives each step whole days at the daily pace" do
    steps = [%{minutes: 30}, %{minutes: 25}, %{minutes: 5}]

    assert %{
             entries: [
               %{first_day: 1, last_day: 2, finishes_on: ~D[2026-12-09]},
               %{first_day: 3, last_day: 4, finishes_on: ~D[2026-12-11]},
               %{first_day: 5, last_day: 5, finishes_on: ~D[2026-12-12]}
             ],
             total_minutes: 60,
             days: 5,
             finishes_on: ~D[2026-12-12]
           } = Schedule.build(steps, 20, ~D[2026-12-08])
  end

  test "a step that ends exactly at the end of a day does not spill over" do
    assert %{entries: [%{last_day: 1}, %{first_day: 2}]} =
             Schedule.build([%{minutes: 20}, %{minutes: 20}], 20, ~D[2026-12-08])
  end

  test "starting later moves every date by the same amount" do
    steps = [%{minutes: 45}]

    assert Schedule.build(steps, 20, ~D[2026-12-08]).finishes_on == ~D[2026-12-10]
    assert Schedule.build(steps, 20, ~D[2026-12-11]).finishes_on == ~D[2026-12-13]
  end

  test "an empty path takes no days" do
    assert %{entries: [], total_minutes: 0, days: 0, finishes_on: nil} =
             Schedule.build([], 20, ~D[2026-12-08])
  end
end
