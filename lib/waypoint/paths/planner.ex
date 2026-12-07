defmodule Waypoint.Paths.Planner do
  @moduledoc """
  Turns gaps into an ordered list of steps, each raising one skill by one level.

  Order follows two rules:

    * a skill below another target in the graph waits until its parent is one
      level ahead, so Phoenix basics come after Elixir basics, not after Elixir
      mastery
    * among the steps that are ready, the lowest level goes first, so the path
      spreads out to the basics of everything before going deep

  Estimates start from a fixed number of hours per level and shrink for years
  of experience and for known sibling skills.
  """

  alias Waypoint.Gaps.Gap
  alias Waypoint.Profiles.ProfileSkill

  @hours_per_level %{aware: 1, beginner: 4, working: 10, advanced: 25, expert: 50}
  @transfer_factor 0.7

  @type step :: %{skill: map(), level: atom(), minutes: pos_integer(), note: String.t() | nil}

  @doc """
  Plans the steps for every gap that is not met yet.

  Options:

    * `:years_experience` - years as a developer, which shortens estimates
  """
  @spec plan([Gap.t()], keyword()) :: [step()]
  def plan(gaps, opts \\ []) do
    factor = experience_factor(Keyword.get(opts, :years_experience, 0))
    open = Enum.reject(gaps, &(&1.status == :met))
    by_skill = Map.new(open, &{&1.skill.id, &1})
    reached = Map.new(open, &{&1.skill.id, rank(Gap.effective_level(&1))})

    pending =
      for {gap, position} <- Enum.with_index(open),
          level_rank <- (reached[gap.skill.id] + 1)..rank(gap.target)//1 do
        %{gap: gap, rank: level_rank, position: position}
      end

    pending
    |> order(reached, by_skill, [])
    |> Enum.map(&to_step(&1, factor))
  end

  @doc "Estimated minutes to reach `level` from the level below it."
  @spec base_minutes(atom()) :: pos_integer()
  def base_minutes(level), do: Map.fetch!(@hours_per_level, level) * 60

  @doc "Experienced developers pick up a new skill faster."
  @spec experience_factor(non_neg_integer()) :: float()
  def experience_factor(years) when years >= 5, do: 0.7
  def experience_factor(years) when years >= 2, do: 0.85
  def experience_factor(_years), do: 1.0

  defp order([], _reached, _by_skill, acc), do: Enum.reverse(acc)

  defp order(pending, reached, by_skill, acc) do
    ready = Enum.filter(pending, &ready?(&1, reached, by_skill))

    case Enum.min_by(ready, &{&1.rank, &1.position}, fn -> nil end) do
      nil ->
        Enum.reverse(acc, Enum.sort_by(pending, &{&1.position, &1.rank}))

      next ->
        order(
          List.delete(pending, next),
          Map.put(reached, next.gap.skill.id, next.rank),
          by_skill,
          [next | acc]
        )
    end
  end

  defp ready?(%{gap: gap, rank: level_rank}, reached, by_skill) do
    previous_done? = reached[gap.skill.id] == level_rank - 1

    parent_ahead? =
      case Map.fetch(by_skill, Map.get(gap.skill, :parent_id)) do
        {:ok, parent} -> reached[parent.skill.id] >= min(level_rank + 1, rank(parent.target))
        :error -> true
      end

    previous_done? and parent_ahead?
  end

  defp to_step(%{gap: gap, rank: level_rank}, factor) do
    level = ProfileSkill.levels() |> Enum.at(level_rank - 1)
    transfer = if gap.transfer_from == [], do: 1.0, else: @transfer_factor
    first_step? = level_rank == rank(Gap.effective_level(gap)) + 1

    %{
      skill: gap.skill,
      level: level,
      minutes: round_to_five(base_minutes(level) * factor * transfer),
      note: note(gap, first_step?)
    }
  end

  defp note(gap, first_step?) do
    [
      gap.transfer_from != [] &&
        "Builds on #{Enum.map_join(gap.transfer_from, ", ", & &1.name)}",
      first_step? && gap.credit && "#{elem(gap.credit, 1).name} already covers the basics"
    ]
    |> Enum.filter(&is_binary/1)
    |> case do
      [] -> nil
      parts -> Enum.join(parts, ". ")
    end
  end

  defp round_to_five(minutes), do: max(5, round(minutes / 5) * 5)

  defp rank(nil), do: 0
  defp rank(level), do: ProfileSkill.rank(level)
end
