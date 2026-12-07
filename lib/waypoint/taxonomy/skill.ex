defmodule Waypoint.Taxonomy.Skill do
  @moduledoc """
  A node in the skill graph.

  Skills imported from the starter kit's `skills.json` keep their graph id and
  have `source: :graph`. Skills added by users get the next free id and have
  `source: :custom`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "skills" do
    field :name, :string
    field :slug, :string
    field :source, Ecto.Enum, values: [:graph, :custom]

    belongs_to :parent, __MODULE__
    has_many :children, __MODULE__, foreign_key: :parent_id

    timestamps(type: :utc_datetime)
  end

  @doc "Changeset for a skill a user adds to the graph."
  def custom_changeset(skill, attrs) do
    skill
    |> cast(attrs, [:name, :parent_id])
    |> validate_required([:name])
    |> update_change(:name, &String.trim/1)
    |> validate_length(:name, min: 1, max: 60)
    |> put_change(:source, :custom)
    |> put_slug()
    |> unique_constraint(:slug, error_key: :name, message: "already exists in the skill graph")
  end

  @doc "Normalises a skill name so `Node.js` and ` node.JS ` collide."
  def slugify(name) do
    name
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/\s+/, " ")
  end

  defp put_slug(changeset) do
    case get_change(changeset, :name) do
      nil -> changeset
      name -> put_change(changeset, :slug, slugify(name))
    end
  end
end
