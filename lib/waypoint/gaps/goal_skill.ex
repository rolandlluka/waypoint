defmodule Waypoint.Gaps.GoalSkill do
  @moduledoc """
  A skill a profile's goal needs, and the level it needs it at.

  `origin` records where the target came from: `:goal` when the rule-based
  matcher found it in the goal, `:agent` when Claude picked it while reading
  the goal, with its `reason`, and `:user` when someone added it by hand or
  changed its level. Reading the goal again refreshes `:goal` and `:agent`
  targets but never touches `:user` ones.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Waypoint.Profiles.{Profile, ProfileSkill}
  alias Waypoint.Taxonomy.Skill

  schema "goal_skills" do
    field :level, Ecto.Enum, values: ProfileSkill.level_mappings()
    field :origin, Ecto.Enum, values: [:goal, :agent, :user]
    field :reason, :string

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  def changeset(goal_skill, attrs) do
    goal_skill
    |> cast(attrs, [:skill_id, :level])
    |> validate_required([:skill_id, :level])
    |> unique_constraint([:profile_id, :skill_id],
      error_key: :skill_id,
      message: "is already a target"
    )
  end

  @doc "Changes the level; a changed level makes the target the user's."
  def level_changeset(goal_skill, attrs) do
    changeset =
      goal_skill
      |> cast(attrs, [:level])
      |> validate_required([:level])

    if changed?(changeset, :level), do: put_change(changeset, :origin, :user), else: changeset
  end
end
