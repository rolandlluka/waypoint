defmodule Waypoint.Paths.LearningStep do
  @moduledoc """
  One step of a learning path: bring one skill up by one level.

  `level` is the level the step reaches, `minutes` the estimated study time,
  `note` why the estimate is shorter, if it is, and `completed_at` when it was
  marked done.

  `raised_skill` records whether finishing the step raised the profile's
  skill, and `level_before` the level it had then, so reopening the step can
  undo exactly that and nothing else.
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

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  def done?(%__MODULE__{completed_at: completed_at}), do: not is_nil(completed_at)
end
