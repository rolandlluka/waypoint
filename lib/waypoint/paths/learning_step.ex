defmodule Waypoint.Paths.LearningStep do
  @moduledoc """
  One step of a learning path: bring one skill up by one level.

  `level` is the level the step reaches, `minutes` the estimated study time
  and `note` why the estimate is shorter, if it is.
  """

  use Ecto.Schema

  alias Waypoint.Profiles.{Profile, ProfileSkill}
  alias Waypoint.Taxonomy.Skill

  schema "learning_steps" do
    field :position, :integer
    field :level, Ecto.Enum, values: ProfileSkill.level_mappings()
    field :minutes, :integer
    field :note, :string

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end
end
