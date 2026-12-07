defmodule Waypoint.Repo.Migrations.CreateProfiles do
  use Ecto.Migration

  def change do
    create table(:profiles) do
      add :name, :string, null: false
      add :years_experience, :integer, null: false, default: 0
      add :goal_kind, :string, null: false
      add :goal, :string, null: false
      add :goal_details, :text
      add :daily_minutes, :integer, null: false, default: 30

      timestamps(type: :utc_datetime)
    end

    create table(:profile_skills) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :restrict), null: false
      add :level, :integer, null: false
      add :years, :integer

      timestamps(type: :utc_datetime)
    end

    create unique_index(:profile_skills, [:profile_id, :skill_id])
    create index(:profile_skills, [:skill_id])
  end
end
