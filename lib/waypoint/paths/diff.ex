defmodule Waypoint.Paths.Diff do
  @moduledoc """
  What changes when a path is rebuilt: which steps are added and dropped,
  and how the study time and finish date move.

  Steps are the same when they bring the same skill to the same level.
  Finished steps are not compared, since a rebuild keeps them.
  """

  alias Waypoint.Paths.Schedule

  defstruct added: [],
            removed: [],
            kept: 0,
            reordered?: false,
            minutes_before: 0,
            minutes_after: 0,
            finish_before: nil,
            finish_after: nil

  @type t :: %__MODULE__{}

  @spec compare([map()], [map()], pos_integer(), Date.t()) :: t()
  def compare(current, planned, daily_minutes, %Date{} = today) do
    current_keys = MapSet.new(current, &key/1)
    planned_keys = MapSet.new(planned, &key/1)
    kept_in_new_order = for step <- planned, key(step) in current_keys, do: key(step)
    kept_in_old_order = for step <- current, key(step) in planned_keys, do: key(step)

    %__MODULE__{
      added: Enum.reject(planned, &(key(&1) in current_keys)),
      removed: Enum.reject(current, &(key(&1) in planned_keys)),
      kept: length(kept_in_new_order),
      reordered?: kept_in_new_order != kept_in_old_order,
      minutes_before: Enum.sum_by(current, & &1.minutes),
      minutes_after: Enum.sum_by(planned, & &1.minutes),
      finish_before: Schedule.build(current, daily_minutes, today).finishes_on,
      finish_after: Schedule.build(planned, daily_minutes, today).finishes_on
    }
  end

  @doc "True when a rebuild would change nothing."
  @spec unchanged?(t()) :: boolean()
  def unchanged?(%__MODULE__{} = diff) do
    diff.added == [] and diff.removed == [] and not diff.reordered? and
      diff.minutes_before == diff.minutes_after
  end

  defp key(step), do: {step.skill.id, step.level}
end
