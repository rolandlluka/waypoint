defmodule Waypoint.Paths.LearningPath do
  @moduledoc """
  The baseline a profile's path is measured against.

  `planned_finish_on` is the finish date when the path was last built. Each
  day without progress pushes the projected finish past it, which is how the
  progress check tells someone they are behind.
  """

  use Ecto.Schema

  alias Waypoint.Profiles.Profile

  schema "learning_paths" do
    field :planned_finish_on, :date

    belongs_to :profile, Profile

    timestamps(type: :utc_datetime)
  end
end
