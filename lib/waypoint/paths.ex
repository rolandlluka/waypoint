defmodule Waypoint.Paths do
  @moduledoc """
  Learning paths: the ordered steps that close a profile's gaps, and when
  each step should be done at the profile's daily pace.
  """

  import Ecto.Query

  alias Waypoint.{Gaps, Repo}
  alias Waypoint.Paths.{LearningStep, Planner, Schedule}
  alias Waypoint.Profiles.Profile

  def list_steps(%Profile{id: profile_id}) do
    Repo.all(
      from s in LearningStep,
        where: s.profile_id == ^profile_id,
        order_by: s.position,
        preload: :skill
    )
  end

  @doc """
  Replaces the profile's path with a new one planned from its current gaps.

  The profile must have its `skills` loaded. Returns `{:error, :no_gaps}`
  when every target is already met.
  """
  def build_path(%Profile{} = profile) do
    case profile |> Gaps.analyze() |> Planner.plan(years_experience: profile.years_experience) do
      [] -> {:error, :no_gaps}
      planned -> replace_steps(profile, planned)
    end
  end

  @doc "Lays the steps out over days at the profile's daily minutes, from `start_date`."
  def schedule(%Profile{daily_minutes: daily_minutes}, steps, start_date \\ Date.utc_today()) do
    Schedule.build(steps, daily_minutes, start_date)
  end

  defp replace_steps(profile, planned) do
    now = DateTime.utc_now(:second)

    rows =
      for {step, position} <- Enum.with_index(planned, 1) do
        %{
          profile_id: profile.id,
          skill_id: step.skill.id,
          position: position,
          level: step.level,
          minutes: step.minutes,
          note: step.note,
          inserted_at: now,
          updated_at: now
        }
      end

    Repo.transact(fn ->
      Repo.delete_all(from s in LearningStep, where: s.profile_id == ^profile.id)
      Repo.insert_all(LearningStep, rows)
      {:ok, list_steps(profile)}
    end)
  end
end
