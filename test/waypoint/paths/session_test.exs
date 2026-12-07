defmodule Waypoint.Paths.SessionTest do
  use ExUnit.Case, async: true

  alias Waypoint.Paths.{LearningStep, Session}

  defp step(minutes, minutes_done \\ 0, sessions_done \\ 0) do
    %LearningStep{
      id: 1,
      level: :beginner,
      minutes: minutes,
      minutes_done: minutes_done,
      sessions_done: sessions_done,
      skill: %{name: "Elixir"}
    }
  end

  test "the first session fills the daily minutes" do
    assert %Session{number: 1, total: 7, minutes: 20, title: title, done_when: done_when} =
             Session.next(step(125), 20)

    assert title =~ "Elixir"
    assert done_when != ""
  end

  test "the last session takes only the minutes left" do
    assert %Session{number: 7, total: 7, minutes: 5} = Session.next(step(125, 120, 6), 20)
  end

  test "a step fits in one session when the daily minutes cover it" do
    assert %Session{number: 1, total: 1, minutes: 40} = Session.next(step(40), 60)
  end

  test "a step whose estimate dropped below the time spent still has a short session" do
    assert %Session{number: 5, total: 5, minutes: 5} = Session.next(step(60, 80, 4), 20)
  end
end
