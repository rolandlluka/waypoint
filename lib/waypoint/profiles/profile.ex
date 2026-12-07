defmodule Waypoint.Profiles.Profile do
  @moduledoc """
  A developer: their experience, the skills they have and the goal they are
  working towards.

  The goal is a role ("Backend engineer at a fintech"), a project ("Ship a
  realtime dashboard") or a new stack ("Elixir and Phoenix").
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Waypoint.Profiles.ProfileSkill

  @goal_kinds [:role, :project, :stack]

  schema "profiles" do
    field :name, :string
    field :years_experience, :integer, default: 0
    field :goal_kind, Ecto.Enum, values: @goal_kinds
    field :goal, :string
    field :goal_details, :string
    field :daily_minutes, :integer, default: 30

    has_many :skills, ProfileSkill

    timestamps(type: :utc_datetime)
  end

  def goal_kinds, do: @goal_kinds

  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:name, :years_experience, :goal_kind, :goal, :goal_details, :daily_minutes])
    |> update_change(:name, &String.trim/1)
    |> update_change(:goal, &String.trim/1)
    |> validate_required([:name, :years_experience, :goal_kind, :goal, :daily_minutes])
    |> validate_length(:name, max: 80)
    |> validate_length(:goal, min: 3, max: 120)
    |> validate_length(:goal_details, max: 2000)
    |> validate_number(:years_experience, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
    |> validate_number(:daily_minutes, greater_than_or_equal_to: 5, less_than_or_equal_to: 480)
  end
end
