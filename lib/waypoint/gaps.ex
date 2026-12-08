defmodule Waypoint.Gaps do
  @moduledoc """
  Gap analysis: the skills a profile's goal needs, and how far the profile is
  from each of them.
  """

  import Ecto.Query

  require Logger

  alias Waypoint.Repo
  alias Waypoint.Gaps.{Analysis, Gap, GoalMatcher, GoalReader, GoalSkill}
  alias Waypoint.Profiles.{Profile, ProfileSkill}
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
  Finds the skills the profile's goal and details need with the rule-based
  `GoalMatcher` and refreshes the generated targets to match, as
  `read_goal/2` does. Returns the targets it added.
  """
  def suggest_targets(%Profile{} = profile) do
    with {:ok, %{added: added}} <- refresh_targets(profile, rule_targets(profile), :goal) do
      {:ok, added}
    end
  end

  @doc """
  Has Claude read the goal and its details and pick the targets, each with a
  reason. When Claude is unavailable or its reply is unusable, falls back to
  the rule-based `GoalMatcher` and says why.

  Either way the generated targets are refreshed: new picks are added, picks
  that changed are updated, and generated targets the goal no longer needs
  are removed. Targets the user added or re-levelled are left alone.

  Returns the targets added and removed, where the picks came from, the
  names of suggestions that were dropped, and the reason for falling back,
  if any. The profile must have its `skills` loaded.
  """
  def read_goal(%Profile{} = profile, opts \\ []) do
    case GoalReader.read(profile, Taxonomy.tree(), opts) do
      {:ok, targets, dropped} ->
        {:ok, changes} = refresh_targets(profile, targets, :agent)
        {:ok, Map.merge(changes, %{source: :agent, dropped: dropped, fallback_reason: nil})}

      {:error, reason} ->
        Logger.info("Goal reader fell back to rules: #{inspect(reason)}")
        {:ok, changes} = refresh_targets(profile, rule_targets(profile), :goal)
        {:ok, Map.merge(changes, %{source: :rules, dropped: [], fallback_reason: reason})}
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

  @doc """
  Changes a target's level. The target then counts as the user's own choice,
  so reading the goal again will not change or remove it.
  """
  def update_target_level(%GoalSkill{} = goal_skill, attrs) do
    goal_skill
    |> GoalSkill.level_changeset(attrs)
    |> Repo.update()
  end

  def remove_target(%GoalSkill{} = goal_skill), do: Repo.delete(goal_skill)

  @doc """
  For a goal the developer already meets, the target each met gap would move
  to: one level above what the developer has. A skill they have at `:expert`
  has nowhere to go and is left out. Returns `{target_id, level}` pairs.
  """
  @spec raises([Gap.t()]) :: [{integer(), atom()}]
  def raises(gaps) do
    for %Gap{status: :met} = gap <- gaps,
        level = next_level(Gap.effective_level(gap)),
        do: {gap.id, level}
  end

  @doc """
  Raises each target the profile already meets by one level above its own,
  so a goal with nothing left to learn becomes a path again. The raised
  targets count as the user's choice. Returns how many changed.
  """
  def raise_met_targets(%Profile{} = profile) do
    raises = profile |> analyze() |> raises()

    Repo.transact(fn ->
      for {id, level} <- raises do
        {:ok, _target} = update_target_level(get_target!(profile, id), %{level: level})
      end

      {:ok, length(raises)}
    end)
  end

  defp next_level(level) do
    case Enum.drop_while(ProfileSkill.levels(), &(&1 != level)) do
      [_level, next | _higher] -> next
      _top_or_none -> nil
    end
  end

  @doc """
  Compares the profile's skills with its targets.

  The profile must have its `skills` loaded, as `Profiles.get_profile!/1` does.
  """
  def analyze(%Profile{skills: profile_skills} = profile) when is_list(profile_skills) do
    Analysis.analyze(list_targets(profile), profile_skills, Taxonomy.tree())
  end

  defdelegate summary(gaps), to: Analysis

  defp rule_targets(profile) do
    GoalMatcher.targets(profile.goal_kind, profile.goal, profile.goal_details, Taxonomy.tree())
  end

  defp refresh_targets(profile, picks, origin) do
    Repo.transact(fn ->
      current = list_targets(profile)

      chosen =
        for target <- current, target.origin == :user, into: MapSet.new(), do: target.skill_id

      picks = Enum.reject(picks, &MapSet.member?(chosen, &1.skill.id))
      picked = MapSet.new(picks, & &1.skill.id)

      generated = Enum.reject(current, &(&1.origin == :user))
      removed = Enum.reject(generated, &MapSet.member?(picked, &1.skill_id))
      Repo.delete_all(from g in GoalSkill, where: g.id in ^Enum.map(removed, & &1.id))

      upsert_targets(profile, picks, origin)

      before = MapSet.new(generated, & &1.skill_id)

      added =
        profile
        |> list_targets()
        |> Enum.filter(&(&1.skill_id in picked and &1.skill_id not in before))

      {:ok, %{added: added, removed: removed}}
    end)
  end

  defp upsert_targets(profile, picks, origin) do
    now = DateTime.utc_now(:second)

    rows =
      for %{skill: skill, level: level} = pick <- picks do
        %{
          profile_id: profile.id,
          skill_id: skill.id,
          level: level,
          origin: origin,
          reason: Map.get(pick, :reason),
          inserted_at: now,
          updated_at: now
        }
      end

    Repo.insert_all(GoalSkill, rows,
      on_conflict: {:replace, [:level, :origin, :reason, :updated_at]},
      conflict_target: [:profile_id, :skill_id]
    )
  end
end
