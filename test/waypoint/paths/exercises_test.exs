defmodule Waypoint.Paths.ExercisesTest do
  use ExUnit.Case, async: true

  alias Waypoint.Paths.Exercises
  alias Waypoint.Profiles.ProfileSkill

  test "every level has exercises written for the skill" do
    for level <- ProfileSkill.levels(), number <- 1..5 do
      exercise = Exercises.pick("Elixir", level, number)

      for text <- [exercise.title, exercise.task, exercise.done_when] do
        assert text != ""
        refute text =~ "{skill}"
      end

      assert exercise.title <> exercise.task =~ "Elixir"
    end
  end

  test "sessions of a milestone get different exercises, then start over" do
    titles = for number <- 1..4, do: Exercises.pick("Go", :aware, number).title

    assert titles |> Enum.take(3) |> Enum.uniq() |> length() == 3
    assert Enum.at(titles, 3) == Enum.at(titles, 0)
  end
end
