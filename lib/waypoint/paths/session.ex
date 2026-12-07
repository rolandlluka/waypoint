defmodule Waypoint.Paths.Session do
  @moduledoc """
  The next study session of a milestone: as much of it as fits in one day's
  study time, with an exercise and a clear point at which it is done.

  A milestone is a `LearningStep`. It takes as many sessions as its
  remaining minutes need at the profile's daily minutes, so a 2-hour step at
  20 minutes a day is six sessions.
  """

  alias Waypoint.Paths.{Exercises, LearningStep}

  @enforce_keys [:step, :number, :total, :minutes, :title, :task, :done_when]
  defstruct @enforce_keys

  @type t :: %__MODULE__{}

  @doc "The next session of an unfinished step. The step needs its `skill` loaded."
  @spec next(%LearningStep{}, pos_integer()) :: t()
  def next(%LearningStep{completed_at: nil} = step, daily_minutes) do
    number = step.sessions_done + 1
    exercise = Exercises.pick(step.skill.name, step.level, number)

    struct!(
      __MODULE__,
      Map.merge(exercise, %{
        step: step,
        number: number,
        total: count(step, daily_minutes),
        minutes: minutes(step, daily_minutes)
      })
    )
  end

  @doc "How long the next session of a step takes."
  @spec minutes(%LearningStep{}, pos_integer()) :: non_neg_integer()
  def minutes(step, daily_minutes), do: min(daily_minutes, LearningStep.remaining_minutes(step))

  @doc "How many sessions a step takes in all: those done plus those left."
  @spec count(%LearningStep{}, pos_integer()) :: non_neg_integer()
  def count(step, daily_minutes) do
    remaining = LearningStep.remaining_minutes(step)
    step.sessions_done + div(remaining + daily_minutes - 1, daily_minutes)
  end
end
