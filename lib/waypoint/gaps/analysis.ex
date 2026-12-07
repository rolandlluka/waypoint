defmodule Waypoint.Gaps.Analysis do
  @moduledoc """
  Compares a profile's skills with its targets, without touching the database.
  """

  alias Waypoint.Gaps.Gap
  alias Waypoint.Profiles.ProfileSkill
  alias Waypoint.Taxonomy.Tree

  @credit_cap :working
  @status_order %{missing: 0, partial: 1, met: 2}

  @doc """
  Builds one `Gap` per target: missing first, then partial, then met, each
  group in skill graph order so prerequisites come before what builds on them.

  `targets` need `:id`, `:skill`, `:level` and `:origin`, and may have a
  `:reason`; `profile_skills` need `:skill_id` and `:level`.
  """
  @spec analyze([map()], [map()], Tree.t()) :: [Gap.t()]
  def analyze(targets, profile_skills, %Tree{} = tree) do
    known = Map.new(profile_skills, &{&1.skill_id, &1.level})

    position =
      tree
      |> Tree.nodes()
      |> Tree.outline()
      |> Enum.with_index()
      |> Map.new(fn {entry, index} -> {entry.id, index} end)

    targets
    |> Enum.map(&gap(&1, known, tree))
    |> Enum.sort_by(&{@status_order[&1.status], Map.get(position, &1.skill.id)})
  end

  @doc "Counts gaps by status."
  @spec summary([Gap.t()]) :: %{missing: integer(), partial: integer(), met: integer()}
  def summary(gaps) do
    Map.merge(%{missing: 0, partial: 0, met: 0}, Enum.frequencies_by(gaps, & &1.status))
  end

  defp gap(target, known, tree) do
    gap = %Gap{
      id: target.id,
      skill: target.skill,
      target: target.level,
      origin: target.origin,
      reason: Map.get(target, :reason),
      current: Map.get(known, target.skill.id),
      credit: credit(target.skill.id, known, tree),
      path: tree |> Tree.ancestors(target.skill.id) |> Enum.map(& &1.name) |> Enum.reverse(),
      status: :missing
    }

    status = status(gap)
    %{gap | status: status, transfer_from: transfer_from(status, target.skill.id, known, tree)}
  end

  defp credit(skill_id, known, tree) do
    tree
    |> Tree.descendants(skill_id)
    |> Enum.flat_map(fn {skill, _distance} ->
      case Map.fetch(known, skill.id) do
        {:ok, level} -> [{cap(level), skill}]
        :error -> []
      end
    end)
    |> Enum.max_by(fn {level, _skill} -> ProfileSkill.rank(level) end, fn -> nil end)
  end

  defp cap(level) do
    if ProfileSkill.rank(level) > ProfileSkill.rank(@credit_cap), do: @credit_cap, else: level
  end

  defp status(gap) do
    cond do
      Gap.levels_to_go(gap) == 0 -> :met
      Gap.effective_level(gap) -> :partial
      true -> :missing
    end
  end

  defp transfer_from(:met, _skill_id, _known, _tree), do: []

  defp transfer_from(_status, skill_id, known, tree) do
    for sibling <- Tree.siblings(tree, skill_id),
        level = Map.get(known, sibling.id),
        level && ProfileSkill.rank(level) >= ProfileSkill.rank(:working),
        do: sibling
  end
end
