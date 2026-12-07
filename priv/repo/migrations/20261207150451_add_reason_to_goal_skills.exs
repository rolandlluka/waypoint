defmodule Waypoint.Repo.Migrations.AddReasonToGoalSkills do
  use Ecto.Migration

  def change do
    alter table(:goal_skills) do
      add :reason, :text
    end
  end
end
