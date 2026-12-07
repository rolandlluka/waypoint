defmodule Waypoint.Repo.Migrations.CreateSkills do
  use Ecto.Migration

  def change do
    create table(:skills) do
      add :name, :string, null: false
      add :slug, :string, null: false
      add :source, :string, null: false
      add :parent_id, references(:skills, on_delete: :restrict)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:skills, [:slug])
    create index(:skills, [:parent_id])
  end
end
