defmodule Waypoint.Repo.Migrations.AddProgressToLearningPaths do
  use Ecto.Migration

  def change do
    alter table(:learning_steps) do
      add :completed_at, :utc_datetime
    end

    create table(:learning_paths) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :planned_finish_on, :date

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learning_paths, [:profile_id])
  end
end
