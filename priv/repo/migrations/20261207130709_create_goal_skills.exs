defmodule Waypoint.Repo.Migrations.CreateGoalSkills do
  use Ecto.Migration

  def change do
    create table(:goal_skills) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :restrict), null: false
      add :level, :integer, null: false
      add :origin, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:goal_skills, [:profile_id, :skill_id])
    create index(:goal_skills, [:skill_id])
  end
end
