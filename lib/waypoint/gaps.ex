defmodule Waypoint.Gaps do
  @moduledoc """
  Gap analysis: the skills a profile's goal needs, and how far the profile is
  from each of them.
  """

  import Ecto.Query

  require Logger

  alias Waypoint.Repo
  alias Waypoint.Gaps.{Analysis, GoalMatcher, GoalReader, GoalSkill}
  alias Waypoint.Profiles.Profile
  alias Waypoint.Taxonomy

  def list_targets(%Profile{id: profile_id}) do
    Repo.all(
      from g in GoalSkill,
        join: s in assoc(g, :skill),
        where: g.profile_id == ^profile_id,
        order_by: s.name,
        preload: [skill: s]
    )
  end

  def get_target!(%Profile{id: profile_id}, id) do
    GoalSkill
    |> Repo.get_by!(id: id, profile_id: profile_id)
    |> Repo.preload(:skill)
  end

  @doc """
  Finds the skills the profile's goal needs in the skill graph and adds the
  ones that are not targets yet. Returns the targets it added.
  """
  def suggest_targets(%Profile{} = profile) do
    targets = GoalMatcher.targets(profile.goal_kind, profile.goal, Taxonomy.tree())
    insert_new_targets(profile, targets, :goal)
  end

  @doc """
  Has Claude read the goal and its details and adds the targets it picks,
  each with a reason. When Claude is unavailable or its reply is unusable,
  falls back to `suggest_targets/1` and says why.

  Returns the targets added, where they came from, the names of suggestions
  that were dropped, and the reason for falling back, if any. The profile
  must have its `skills` loaded.
  """
  def read_goal(%Profile{} = profile, opts \\ []) do
    case GoalReader.read(profile, Taxonomy.tree(), opts) do
      {:ok, targets, dropped} ->
        {:ok, added} = insert_new_targets(profile, targets, :agent)
        {:ok, %{source: :agent, added: added, dropped: dropped, fallback_reason: nil}}

      {:error, reason} ->
        Logger.info("Goal reader fell back to rules: #{inspect(reason)}")
        {:ok, added} = suggest_targets(profile)
        {:ok, %{source: :rules, added: added, dropped: [], fallback_reason: reason}}
    end
  end

  def change_target(%GoalSkill{} = goal_skill, attrs \\ %{}) do
    GoalSkill.changeset(goal_skill, attrs)
  end

  @doc "Adds a target skill by hand."
  def add_target(%Profile{} = profile, attrs) do
    %GoalSkill{profile_id: profile.id, origin: :user}
    |> GoalSkill.changeset(attrs)
    |> Ecto.Changeset.validate_change(:skill_id, fn :skill_id, skill_id ->
      if Taxonomy.skill_exists?(skill_id), do: [], else: [skill_id: "does not exist"]
    end)
    |> Repo.insert()
    |> case do
      {:ok, goal_skill} -> {:ok, Repo.preload(goal_skill, :skill)}
      error -> error
    end
  end

  def update_target_level(%GoalSkill{} = goal_skill, attrs) do
    goal_skill
    |> GoalSkill.level_changeset(attrs)
    |> Repo.update()
  end

  def remove_target(%GoalSkill{} = goal_skill), do: Repo.delete(goal_skill)

  @doc """
  Compares the profile's skills with its targets.

  The profile must have its `skills` loaded, as `Profiles.get_profile!/1` does.
  """
  def analyze(%Profile{skills: profile_skills} = profile) when is_list(profile_skills) do
    Analysis.analyze(list_targets(profile), profile_skills, Taxonomy.tree())
  end

  defdelegate summary(gaps), to: Analysis

  defp insert_new_targets(profile, targets, origin) do
    existing = profile |> list_targets() |> MapSet.new(& &1.skill_id)
    now = DateTime.utc_now(:second)

    rows =
      for %{skill: skill, level: level} = target <- targets,
          not MapSet.member?(existing, skill.id) do
        %{
          profile_id: profile.id,
          skill_id: skill.id,
          level: level,
          origin: origin,
          reason: Map.get(target, :reason),
          inserted_at: now,
          updated_at: now
        }
      end

    {_count, added} =
      Repo.insert_all(GoalSkill, rows,
        on_conflict: :nothing,
        conflict_target: [:profile_id, :skill_id],
        returning: true
      )

    {:ok, Repo.preload(added, :skill)}
  end
end
