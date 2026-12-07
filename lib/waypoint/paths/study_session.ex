defmodule Waypoint.Paths.StudySession do
  @moduledoc """
  A study session someone finished: the minutes they put into bringing one
  skill to one level.

  Sessions belong to the skill and level rather than to a step row, so they
  still count when the path is rebuilt and the step is planned again.
  """

  use Ecto.Schema

  alias Waypoint.Profiles.{Profile, ProfileSkill}
  alias Waypoint.Taxonomy.Skill

  schema "study_sessions" do
    field :level, Ecto.Enum, values: ProfileSkill.level_mappings()
    field :minutes, :integer
    field :completed_at, :utc_datetime

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end
end
