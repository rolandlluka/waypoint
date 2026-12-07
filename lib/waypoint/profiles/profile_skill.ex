defmodule Waypoint.Profiles.ProfileSkill do
  @moduledoc """
  A skill a developer has, how well they know it and for how many years.

  Levels are stored as 1 to 5 so they can be compared and subtracted when
  working out gaps.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Waypoint.Profiles.Profile
  alias Waypoint.Taxonomy.Skill

  @levels [aware: 1, beginner: 2, working: 3, advanced: 4, expert: 5]

  schema "profile_skills" do
    field :level, Ecto.Enum, values: @levels
    field :years, :integer

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  @doc "Level names in order, lowest first."
  def levels, do: Keyword.keys(@levels)

  @doc "Level names with their stored numbers, for other schemas that store a level."
  def level_mappings, do: @levels

  @doc "The numeric rank of a level, from 1 for `:aware` to 5 for `:expert`."
  def rank(level), do: Keyword.fetch!(@levels, level)

  @doc "The level below, or `nil` below `:aware`."
  def previous_level(level) do
    case rank(level) do
      1 -> nil
      rank -> levels() |> Enum.at(rank - 2)
    end
  end

  def changeset(profile_skill, attrs) do
    profile_skill
    |> cast(attrs, [:skill_id, :level, :years])
    |> validate_required([:skill_id, :level])
    |> validate_number(:years, greater_than_or_equal_to: 0, less_than_or_equal_to: 50)
    |> unique_constraint([:profile_id, :skill_id],
      error_key: :skill_id,
      message: "is already in this profile"
    )
  end

  @doc "Changeset for changing level or years of a skill already in a profile."
  def update_changeset(profile_skill, attrs) do
    profile_skill
    |> cast(attrs, [:level, :years])
    |> validate_required([:level])
    |> validate_number(:years, greater_than_or_equal_to: 0, less_than_or_equal_to: 50)
  end
end
