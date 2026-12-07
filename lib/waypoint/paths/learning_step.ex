defmodule Waypoint.Paths.LearningStep do
  @moduledoc """
  One step of a learning path: bring one skill up by one level.

  `level` is the level the step reaches, `minutes` the estimated study time,
  `note` why the estimate is shorter, if it is, and `completed_at` when it was
  marked done.

  `raised_skill` records whether finishing the step raised the profile's
  skill, and `level_before` the level it had then, so reopening the step can
  undo exactly that and nothing else.

  `minutes_done` and `sessions_done` are filled in from the study sessions
  for the step's skill and level when steps are listed.
  """

  use Ecto.Schema

  alias Waypoint.Profiles.{Profile, ProfileSkill}
  alias Waypoint.Taxonomy.Skill

  schema "learning_steps" do
    field :position, :integer
    field :level, Ecto.Enum, values: ProfileSkill.level_mappings()
    field :minutes, :integer
    field :note, :string
    field :completed_at, :utc_datetime
    field :raised_skill, :boolean, default: false
    field :level_before, Ecto.Enum, values: ProfileSkill.level_mappings()
    field :minutes_done, :integer, virtual: true, default: 0
    field :sessions_done, :integer, virtual: true, default: 0

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  @shortest_session 5

  def done?(%__MODULE__{completed_at: completed_at}), do: not is_nil(completed_at)

  @doc """
  Study minutes left before the step is done. An unfinished step always has
  at least a short session left, even if a rebuild lowered its estimate
  below the time already spent on it.
  """
  def remaining_minutes(%__MODULE__{completed_at: %DateTime{}}), do: 0

  def remaining_minutes(%__MODULE__{minutes: minutes, minutes_done: done}) do
    max(minutes - done, @shortest_session)
  end
end
