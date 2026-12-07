defmodule Waypoint.Repo.Migrations.CreateLearningSteps do
  use Ecto.Migration

  def change do
    create table(:learning_steps) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :restrict), null: false
      add :position, :integer, null: false
      add :level, :integer, null: false
      add :minutes, :integer, null: false
      add :note, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learning_steps, [:profile_id, :position])
    create index(:learning_steps, [:skill_id])
  end
end
