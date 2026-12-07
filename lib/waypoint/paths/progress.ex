defmodule Waypoint.Paths.Progress do
  @moduledoc """
  Where someone stands on their path: what is done, what comes next, and
  whether they are ahead of or behind the finish date planned when the path
  was built.

  What is left is always scheduled from a start date the caller gives, today
  or tomorrow, so a missed day moves the projected finish one day later and
  shows up as a day behind. Unfinished steps count only the minutes their
  study sessions have not covered yet.
  """

  alias Waypoint.Paths.{LearningStep, Schedule}

  defstruct [
    :done_count,
    :total_count,
    :done_minutes,
    :total_minutes,
    :next_step,
    :schedule,
    :planned_finish,
    :projected_finish,
    :days_behind,
    :status
  ]

  @type status :: :empty | :done | :behind | :ahead | :on_track
  @type t :: %__MODULE__{status: status()}

  @spec check([%LearningStep{}], Date.t() | nil, pos_integer(), Date.t()) :: t()
  def check(steps, planned_finish, daily_minutes, %Date{} = start_on) do
    {done, pending} = Enum.split_with(steps, &LearningStep.done?/1)
    schedule = remaining_schedule(pending, daily_minutes, start_on)

    days_behind =
      if planned_finish && schedule.finishes_on,
        do: Date.diff(schedule.finishes_on, planned_finish)

    %__MODULE__{
      done_count: length(done),
      total_count: length(steps),
      done_minutes:
        Enum.sum_by(done, & &1.minutes) + Enum.sum_by(pending, &min(&1.minutes_done, &1.minutes)),
      total_minutes: Enum.sum_by(steps, & &1.minutes),
      next_step: List.first(pending),
      schedule: schedule,
      planned_finish: planned_finish,
      projected_finish: schedule.finishes_on,
      days_behind: days_behind,
      status: status(steps, pending, days_behind)
    }
  end

  @doc "Lays out the minutes left on unfinished steps over days from `start_on`."
  @spec remaining_schedule([%LearningStep{}], pos_integer(), Date.t()) :: Schedule.t()
  def remaining_schedule(steps, daily_minutes, %Date{} = start_on) do
    steps
    |> Enum.reject(&LearningStep.done?/1)
    |> Enum.map(&%{&1 | minutes: LearningStep.remaining_minutes(&1)})
    |> Schedule.build(daily_minutes, start_on)
  end

  @doc "Share of the planned minutes that are done, from 0 to 100."
  @spec percent(t()) :: non_neg_integer()
  def percent(%__MODULE__{total_minutes: 0}), do: 0
  def percent(%__MODULE__{done_minutes: done, total_minutes: total}), do: div(done * 100, total)

  defp status([], _pending, _days_behind), do: :empty
  defp status(_steps, [], _days_behind), do: :done
  defp status(_steps, _pending, days) when is_integer(days) and days > 0, do: :behind
  defp status(_steps, _pending, days) when is_integer(days) and days < 0, do: :ahead
  defp status(_steps, _pending, _days_behind), do: :on_track
end
