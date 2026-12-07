defmodule Waypoint.Paths do
  @moduledoc """
  Learning paths: the ordered steps that close a profile's gaps, when each
  step should be done at the profile's daily pace, and progress along them.

  Functions that depend on the date take `today: date` (and `now:` for
  timestamps) so tests and demo data can move the clock.
  """

  import Ecto.Query

  alias Waypoint.{Gaps, Profiles, Repo}
  alias Waypoint.Paths.{Diff, LearningPath, LearningStep, Planner, Progress, Schedule}
  alias Waypoint.Profiles.Profile

  def get_path(%Profile{id: profile_id}), do: Repo.get_by(LearningPath, profile_id: profile_id)

  def list_steps(%Profile{id: profile_id}) do
    Repo.all(
      from s in LearningStep,
        where: s.profile_id == ^profile_id,
        order_by: s.position,
        preload: :skill
    )
  end

  def get_step!(%Profile{id: profile_id}, id) do
    LearningStep
    |> Repo.get_by!(id: id, profile_id: profile_id)
    |> Repo.preload(:skill)
  end

  @doc """
  The steps the planner would choose now, from the profile's current gaps.

  The profile must have its `skills` loaded.
  """
  def plan(%Profile{} = profile) do
    profile
    |> Gaps.analyze()
    |> Planner.plan(years_experience: profile.years_experience)
  end

  @doc """
  What a rebuild would change, or `:unchanged`.

  Lets the page warn that the goal or skills moved since the path was built.
  """
  def preview_rebuild(%Profile{} = profile, steps, opts \\ []) do
    pending = Enum.reject(steps, &LearningStep.done?/1)
    diff = Diff.compare(pending, plan(profile), profile.daily_minutes, today(opts))

    if Diff.unchanged?(diff), do: :unchanged, else: {:changed, diff}
  end

  @doc """
  Plans the path again from the profile's current gaps.

  Finished steps are kept at the top; unfinished ones are replaced. The
  planned finish date is reset, so being behind starts again from zero.
  Returns the new steps and a `Diff` of what changed.
  """
  def build_path(%Profile{} = profile, opts \\ []) do
    today = today(opts)
    {done, pending} = profile |> list_steps() |> Enum.split_with(&LearningStep.done?/1)

    case plan(profile) do
      [] when done == [] ->
        {:error, :no_gaps}

      planned ->
        diff = Diff.compare(pending, planned, profile.daily_minutes, today)

        Repo.transact(fn ->
          replace_pending(profile, done, planned)
          put_planned_finish(profile, Schedule.build(planned, profile.daily_minutes, today))
          {:ok, %{steps: list_steps(profile), diff: diff}}
        end)
    end
  end

  @doc "Lays steps out over days at the profile's daily minutes, from `:today`."
  def schedule(%Profile{daily_minutes: daily_minutes}, steps, opts \\ []) do
    Schedule.build(steps, daily_minutes, today(opts))
  end

  @doc "Where the profile stands on its path today."
  def progress(%Profile{} = profile, steps, opts \\ []) do
    planned_finish =
      case get_path(profile) do
        %LearningPath{planned_finish_on: date} -> date
        nil -> nil
      end

    Progress.check(steps, planned_finish, profile.daily_minutes, today(opts))
  end

  @doc """
  Marks a step done and raises the profile's skill to the step's level, so
  gaps and future rebuilds see the progress.
  """
  def complete_step(profile, step, opts \\ [])

  def complete_step(%Profile{} = profile, %LearningStep{completed_at: nil} = step, opts) do
    now = Keyword.get_lazy(opts, :now, fn -> DateTime.utc_now(:second) end)

    Repo.transact(fn ->
      with {:ok, step} <- step |> Ecto.Changeset.change(completed_at: now) |> Repo.update(),
           {:ok, _profile_skill} <- Profiles.raise_skill_level(profile, step.skill_id, step.level) do
        {:ok, step}
      end
    end)
  end

  def complete_step(_profile, %LearningStep{} = step, _opts), do: {:ok, step}

  @doc "Marks a finished step as not done and takes back the level it gave."
  def reopen_step(%Profile{} = profile, %LearningStep{completed_at: %DateTime{}} = step) do
    Repo.transact(fn ->
      with {:ok, step} <- step |> Ecto.Changeset.change(completed_at: nil) |> Repo.update(),
           {:ok, _} <- Profiles.lower_skill_level(profile, step.skill_id, step.level) do
        {:ok, step}
      end
    end)
  end

  def reopen_step(_profile, %LearningStep{} = step), do: {:ok, step}

  defp replace_pending(profile, done, planned) do
    Repo.delete_all(
      from s in LearningStep, where: s.profile_id == ^profile.id and is_nil(s.completed_at)
    )

    done
    |> Enum.with_index(1)
    |> Enum.each(fn {step, position} ->
      step |> Ecto.Changeset.change(position: position) |> Repo.update!()
    end)

    now = DateTime.utc_now(:second)

    rows =
      for {step, position} <- Enum.with_index(planned, length(done) + 1) do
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

    Repo.insert_all(LearningStep, rows)
  end

  defp put_planned_finish(profile, %{finishes_on: finishes_on}) do
    now = DateTime.utc_now(:second)

    Repo.insert_all(
      LearningPath,
      [
        %{
          profile_id: profile.id,
          planned_finish_on: finishes_on,
          inserted_at: now,
          updated_at: now
        }
      ],
      on_conflict: {:replace, [:planned_finish_on, :updated_at]},
      conflict_target: :profile_id
    )
  end

  defp today(opts), do: Keyword.get_lazy(opts, :today, &Date.utc_today/0)
end
