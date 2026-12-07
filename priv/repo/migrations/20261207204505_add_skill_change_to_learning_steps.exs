defmodule Waypoint.Repo.Migrations.AddSkillChangeToLearningSteps do
  use Ecto.Migration

  def change do
    alter table(:learning_steps) do
      add :raised_skill, :boolean, null: false, default: false
      add :level_before, :integer
    end

    execute(
      """
      UPDATE learning_steps
      SET raised_skill = 1, level_before = NULLIF(level - 1, 0)
      WHERE completed_at IS NOT NULL
      """,
      ""
    )
  end
end
