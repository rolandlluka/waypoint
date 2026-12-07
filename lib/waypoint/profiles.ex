defmodule Waypoint.Profiles do
  @moduledoc """
  Developer profiles: experience, current skills and the goal they work towards.
  """

  import Ecto.Query

  alias Waypoint.Repo
  alias Waypoint.Profiles.{Profile, ProfileSkill}
  alias Waypoint.Taxonomy

  def list_profiles do
    Repo.all(from p in Profile, order_by: [desc: p.inserted_at, desc: p.id], preload: :skills)
  end

  @doc "Gets a profile with its skills, strongest first."
  def get_profile!(id) do
    Profile
    |> Repo.get!(id)
    |> Repo.preload(skills: skills_query())
  end

  def change_profile(%Profile{} = profile, attrs \\ %{}) do
    Profile.changeset(profile, attrs)
  end

  def create_profile(attrs) do
    %Profile{}
    |> Profile.changeset(attrs)
    |> Repo.insert()
  end

  def update_profile(%Profile{} = profile, attrs) do
    profile
    |> Profile.changeset(attrs)
    |> Repo.update()
  end

  def delete_profile(%Profile{} = profile), do: Repo.delete(profile)

  def get_profile_skill!(%Profile{id: profile_id}, id) do
    Repo.one!(from ps in skills_query(), where: ps.profile_id == ^profile_id and ps.id == ^id)
  end

  def change_profile_skill(%ProfileSkill{} = profile_skill, attrs \\ %{}) do
    ProfileSkill.changeset(profile_skill, attrs)
  end

  @doc "Adds a skill from the skill graph to a profile."
  def add_skill(%Profile{} = profile, attrs) do
    %ProfileSkill{profile_id: profile.id}
    |> ProfileSkill.changeset(attrs)
    |> Ecto.Changeset.validate_change(:skill_id, fn :skill_id, skill_id ->
      if Taxonomy.skill_exists?(skill_id), do: [], else: [skill_id: "does not exist"]
    end)
    |> Repo.insert()
    |> preload_skill()
  end

  @doc "Changes the level or years of a skill already in a profile."
  def update_skill(%ProfileSkill{} = profile_skill, attrs) do
    profile_skill
    |> ProfileSkill.update_changeset(attrs)
    |> Repo.update()
    |> preload_skill()
  end

  def remove_skill(%ProfileSkill{} = profile_skill), do: Repo.delete(profile_skill)

  @doc """
  Raises a skill to `level`, adding it if the profile lacks it.

  A level that is already as high or higher is kept.
  """
  def raise_skill_level(%Profile{} = profile, skill_id, level) do
    case Repo.get_by(ProfileSkill, profile_id: profile.id, skill_id: skill_id) do
      nil ->
        add_skill(profile, %{skill_id: skill_id, level: level})

      %ProfileSkill{level: current} = profile_skill ->
        if ProfileSkill.rank(current) >= ProfileSkill.rank(level),
          do: {:ok, profile_skill},
          else: update_skill(profile_skill, %{level: level})
    end
  end

  @doc """
  Undoes `raise_skill_level/3`: when the skill is at `level`, moves it one
  level down, or removes it if `level` is `:aware`. Any other level is kept,
  since the profile has changed since.
  """
  def lower_skill_level(%Profile{} = profile, skill_id, level) do
    case Repo.get_by(ProfileSkill, profile_id: profile.id, skill_id: skill_id) do
      %ProfileSkill{level: ^level} = profile_skill ->
        case ProfileSkill.previous_level(level) do
          nil -> Repo.delete(profile_skill)
          below -> update_skill(profile_skill, %{level: below})
        end

      other ->
        {:ok, other}
    end
  end

  defp skills_query do
    from ps in ProfileSkill,
      join: s in assoc(ps, :skill),
      order_by: [desc: ps.level, asc: s.name],
      preload: [skill: s]
  end

  defp preload_skill({:ok, profile_skill}), do: {:ok, Repo.preload(profile_skill, :skill)}
  defp preload_skill(error), do: error
end
