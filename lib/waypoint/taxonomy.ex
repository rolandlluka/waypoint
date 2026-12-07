defmodule Waypoint.Taxonomy do
  @moduledoc """
  The skill graph: the starter kit's skills plus the ones users add.
  """

  import Ecto.Query

  alias Waypoint.Repo
  alias Waypoint.Taxonomy.{Skill, Tree}

  @doc "Lists every skill, sorted by name."
  def list_skills do
    Repo.all(from s in Skill, order_by: s.name)
  end

  def get_skill!(id), do: Repo.get!(Skill, id)

  def skill_exists?(id), do: Repo.exists?(from s in Skill, where: s.id == ^id)

  @doc "Finds a skill by name, ignoring case and extra spaces."
  def get_skill_by_name(name) do
    Repo.get_by(Skill, slug: Skill.slugify(name))
  end

  @doc """
  The skill graph flattened for display, optionally filtered by a search term.

  See `Waypoint.Taxonomy.Tree.outline/1` for the shape of each entry.
  """
  def outline(query \\ "") do
    list_skills()
    |> Tree.outline()
    |> filter_outline(Skill.slugify(query))
  end

  @doc "The whole skill graph indexed for lookups."
  def tree, do: Tree.new(list_skills())

  @doc "Counts skills per source, for example `%{graph: 100, custom: 4}`."
  def count_by_source do
    counts =
      from(s in Skill, group_by: s.source, select: {s.source, count(s.id)})
      |> Repo.all()
      |> Map.new()

    Map.merge(%{graph: 0, custom: 0}, counts)
  end

  def change_custom_skill(%Skill{} = skill \\ %Skill{}, attrs \\ %{}) do
    Skill.custom_changeset(skill, attrs)
  end

  @doc "Adds a skill that is missing from the starter kit's graph."
  def create_custom_skill(attrs) do
    %Skill{}
    |> Skill.custom_changeset(attrs)
    |> validate_parent_exists()
    |> Repo.insert()
  end

  @doc """
  Removes a skill a user added.

  Skills from the starter kit's graph, skills that still have children and
  skills a profile has or aims for are kept.
  """
  def delete_custom_skill(%Skill{source: :graph}), do: {:error, :graph_skill}

  def delete_custom_skill(%Skill{id: id} = skill) do
    cond do
      Repo.exists?(from s in Skill, where: s.parent_id == ^id) ->
        {:error, :has_children}

      Enum.any?(~w(profile_skills goal_skills learning_steps), &referenced?(&1, id)) ->
        {:error, :in_use}

      true ->
        Repo.delete(skill)
    end
  end

  defp referenced?(table, skill_id) do
    Repo.exists?(from r in table, where: r.skill_id == ^skill_id)
  end

  @doc """
  Imports the starter kit's `skills.json`.

  Graph ids become primary keys, so running it again updates skills in place
  and keeps the ids that profiles and paths refer to.
  """
  def import_graph(path) do
    with {:ok, json} <- File.read(path),
         {:ok, raw} <- Jason.decode(json),
         {:ok, entries} <- parse_entries(raw),
         {:ok, ordered} <- Tree.parents_first(entries) do
      upsert_graph(ordered)
    end
  end

  defp parse_entries(raw) when is_list(raw) do
    Enum.reduce_while(raw, {:ok, []}, fn
      %{"id" => id, "name" => name, "parent_id" => parent_id}, {:ok, acc}
      when is_integer(id) and is_binary(name) and (is_integer(parent_id) or is_nil(parent_id)) ->
        {:cont, {:ok, [%{id: id, name: name, parent_id: parent_id} | acc]}}

      entry, _acc ->
        {:halt, {:error, {:invalid_entry, entry}}}
    end)
  end

  defp parse_entries(_raw), do: {:error, :not_a_list}

  defp upsert_graph(entries) do
    now = DateTime.utc_now(:second)

    rows =
      Enum.map(entries, fn entry ->
        Map.merge(entry, %{
          slug: Skill.slugify(entry.name),
          source: :graph,
          inserted_at: now,
          updated_at: now
        })
      end)

    {count, _} =
      Repo.insert_all(Skill, rows,
        on_conflict: {:replace, [:name, :slug, :parent_id, :updated_at]},
        conflict_target: :id
      )

    {:ok, count}
  end

  defp filter_outline(outline, ""), do: outline

  defp filter_outline(outline, query) do
    Enum.filter(outline, &String.contains?(&1.skill.slug, query))
  end

  defp validate_parent_exists(changeset) do
    Ecto.Changeset.validate_change(changeset, :parent_id, fn :parent_id, parent_id ->
      if skill_exists?(parent_id), do: [], else: [parent_id: "does not exist"]
    end)
  end
end
