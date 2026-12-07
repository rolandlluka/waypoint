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

  defp skills_query do
    from ps in ProfileSkill,
      join: s in assoc(ps, :skill),
      order_by: [desc: ps.level, asc: s.name],
      preload: [skill: s]
  end

  defp preload_skill({:ok, profile_skill}), do: {:ok, Repo.preload(profile_skill, :skill)}
  defp preload_skill(error), do: error
end
