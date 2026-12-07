defmodule Waypoint.Gaps.Gap do
  @moduledoc """
  How far a profile is from one target skill.

    * `current` - the level the profile has in the skill itself, if any
    * `credit` - `{level, skill}` when a more specific skill the profile knows
      covers this one, for example MySQL covering SQL, capped at `:working`
    * `status` - `:missing`, `:partial` or `:met`, from the better of the two
    * `reason` - why Claude picked the target, when it did
    * `transfer_from` - known skills that share a parent with this one, so
      learning it should go faster
  """

  alias Waypoint.Profiles.ProfileSkill

  @enforce_keys [:id, :skill, :target, :status]
  defstruct [
    :id,
    :skill,
    :target,
    :origin,
    :reason,
    :current,
    :credit,
    :status,
    path: [],
    transfer_from: []
  ]

  @type t :: %__MODULE__{}

  @doc "The level the profile effectively has, counting credit from related skills."
  def effective_level(%__MODULE__{current: current, credit: credit}) do
    [current, credit && elem(credit, 0)]
    |> Enum.reject(&is_nil/1)
    |> Enum.max_by(&ProfileSkill.rank/1, fn -> nil end)
  end

  @doc "How many levels are left to climb, 0 when the target is met."
  def levels_to_go(%__MODULE__{target: target} = gap) do
    have = gap |> effective_level() |> rank()
    max(ProfileSkill.rank(target) - have, 0)
  end

  defp rank(nil), do: 0
  defp rank(level), do: ProfileSkill.rank(level)
end
