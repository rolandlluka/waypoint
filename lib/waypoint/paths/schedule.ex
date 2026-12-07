defmodule Waypoint.Paths.Schedule do
  @moduledoc """
  Lays steps out over days, given how many minutes a day someone can study.

  Days are counted from a start date, so the same steps rescheduled from a
  later date simply move, which is what happens after a missed day.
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
    {entries, total_minutes} =
      Enum.map_reduce(steps, 0, fn step, done ->
        finished = done + step.minutes
        last_day = day_of(finished - 1, daily_minutes)

        entry = %{
          step: step,
          first_day: day_of(done, daily_minutes),
          last_day: last_day,
          finishes_on: Date.add(start_date, last_day - 1)
        }

        {entry, finished}
      end)

    days = ceil_div(total_minutes, daily_minutes)

    %{
      entries: entries,
      total_minutes: total_minutes,
      days: days,
      finishes_on: if(days > 0, do: Date.add(start_date, days - 1))
    }
  end

  defp day_of(minute, daily_minutes), do: div(minute, daily_minutes) + 1

  defp ceil_div(a, b), do: div(a + b - 1, b)
end
