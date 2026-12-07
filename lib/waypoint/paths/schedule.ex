defmodule Waypoint.Paths.Schedule do
  @moduledoc """
  Lays steps out over days, given how many minutes a day someone can study.

  Each day's study session works on one step, the way the Today page hands
  them out, so a step takes whole days: 25 minutes at 20 a day is two days,
  the second one short. Days are counted from a start date, so the same
  steps rescheduled from a later date simply move, which is what happens
  after a missed day.
  """

  @type entry :: %{
          step: map(),
          first_day: pos_integer(),
          last_day: pos_integer(),
          finishes_on: Date.t()
        }

  @type t :: %{
          entries: [entry()],
          total_minutes: non_neg_integer(),
          days: non_neg_integer(),
          finishes_on: Date.t() | nil
        }

  @spec build([%{minutes: pos_integer()}], pos_integer(), Date.t()) :: t()
  def build(steps, daily_minutes, %Date{} = start_date) when daily_minutes > 0 do
    {entries, days} =
      Enum.map_reduce(steps, 0, fn step, days_before ->
        last_day = days_before + ceil_div(step.minutes, daily_minutes)

        entry = %{
          step: step,
          first_day: days_before + 1,
          last_day: last_day,
          finishes_on: Date.add(start_date, last_day - 1)
        }

        {entry, last_day}
      end)

    %{
      entries: entries,
      total_minutes: Enum.sum_by(steps, & &1.minutes),
      days: days,
      finishes_on: if(days > 0, do: Date.add(start_date, days - 1))
    }
  end

  defp ceil_div(a, b), do: div(a + b - 1, b)
end
