defmodule Waypoint.Repo.Migrations.CreateStudySessions do
  use Ecto.Migration

  def change do
    create table(:study_sessions) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :delete_all), null: false
      add :level, :integer, null: false
      add :minutes, :integer, null: false
      add :completed_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:study_sessions, [:profile_id, :skill_id, :level])
    create index(:study_sessions, [:profile_id, :completed_at])
  end
end
