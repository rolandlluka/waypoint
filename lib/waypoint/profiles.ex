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

  @doc "The oldest profile with this name, with its skills, or `nil`."
  def get_profile_by_name(name) do
    Repo.one(
      from p in Profile,
        where: p.name == ^name,
        order_by: p.id,
        limit: 1,
        preload: [skills: ^skills_query()]
    )
  end

  def change_profile(%Profile{} = profile, attrs \\ %{}) do
    Profile.changeset(profile, attrs)
  end

  def create_profile(attrs) do
    %Profile{}
    |> Profile.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates a profile together with the skills it already has, all at one
  level, or nothing at all. The start page uses it: levels can be changed
  on the profile afterwards.
  """
  def create_profile_with_skills(attrs, skill_ids, level \\ :working) do
    Repo.transact(fn ->
      with {:ok, profile} <- create_profile(attrs),
           :ok <- add_skills(profile, skill_ids, level) do
        {:ok, profile}
      end
    end)
  end

  defp add_skills(profile, skill_ids, level) do
    Enum.reduce_while(skill_ids, :ok, fn skill_id, :ok ->
      case add_skill(profile, %{skill_id: skill_id, level: level}) do
        {:ok, _profile_skill} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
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
  Raises a skill to `level`, adding it if the profile lacks it. A level that
  is already as high or higher is kept.

  Returns what changed, so the raise can be undone exactly: `:unchanged`, or
  `{:raised, previous}` where `previous` is the old level, or `nil` when the
  skill was added.
  """
  def raise_skill_level(%Profile{} = profile, skill_id, level) do
    case Repo.get_by(ProfileSkill, profile_id: profile.id, skill_id: skill_id) do
      nil ->
        with {:ok, _added} <- add_skill(profile, %{skill_id: skill_id, level: level}),
             do: {:ok, {:raised, nil}}

      %ProfileSkill{level: current} = profile_skill ->
        if ProfileSkill.rank(current) >= ProfileSkill.rank(level) do
          {:ok, :unchanged}
        else
          with {:ok, _raised} <- update_skill(profile_skill, %{level: level}),
               do: {:ok, {:raised, current}}
        end
    end
  end

  @doc """
  Undoes a raise from `raise_skill_level/3`: if the skill is still at
  `level`, puts it back to `previous`, or removes it when `previous` is nil.
  A skill someone has changed since is left alone.
  """
  def restore_skill_level(%Profile{} = profile, skill_id, level, previous) do
    case Repo.get_by(ProfileSkill, profile_id: profile.id, skill_id: skill_id) do
      %ProfileSkill{level: ^level} = profile_skill when is_nil(previous) ->
        Repo.delete(profile_skill)

      %ProfileSkill{level: ^level} = profile_skill ->
        update_skill(profile_skill, %{level: previous})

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
