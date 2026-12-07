defmodule Waypoint.Paths do
  @moduledoc """
  Learning paths: the ordered steps that close a profile's gaps, when each
  step should be done at the profile's daily pace, and progress along them.

  Each step is a milestone worked through in study sessions that fit the
  profile's daily minutes. Finishing the last session of a milestone
  finishes the step and raises the profile's skill.

  Functions that depend on the date take `today: date` (and `now:` for
  timestamps) so tests and demo data can move the clock.
  """

  import Ecto.Query

  alias Waypoint.{Gaps, Profiles, Repo}

  alias Waypoint.Paths.{
    Diff,
    LearningPath,
    LearningStep,
    Planner,
    Progress,
    Schedule,
    Session,
    StudySession
  }

  alias Waypoint.Profiles.Profile

  def get_path(%Profile{id: profile_id}), do: Repo.get_by(LearningPath, profile_id: profile_id)

  @doc "The ids of profiles that have a learning path with steps."
  def profile_ids_with_steps do
    MapSet.new(Repo.all(from s in LearningStep, distinct: true, select: s.profile_id))
  end

  @doc "True once the profile has a path to work through."
  def has_path?(%Profile{id: profile_id}) do
    Repo.exists?(from s in LearningStep, where: s.profile_id == ^profile_id)
  end

  @doc "The profile's steps in order, with their skill and session progress."
  def list_steps(%Profile{id: profile_id} = profile) do
    from(s in LearningStep,
      where: s.profile_id == ^profile_id,
      order_by: s.position,
      preload: :skill
    )
    |> Repo.all()
    |> with_sessions(profile)
  end

  def get_step!(%Profile{id: profile_id} = profile, id) do
    LearningStep
    |> Repo.get_by!(id: id, profile_id: profile_id)
    |> Repo.preload(:skill)
    |> List.wrap()
    |> with_sessions(profile)
    |> hd()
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

  Finished steps are kept at the top; unfinished ones are replaced, or
  dropped when no gaps are left. The planned finish date is reset, so being
  behind starts again from zero. Returns the new steps and a `Diff` of what
  changed, or `{:error, :no_gaps}` when there is no path and nothing to plan.
  """
  def build_path(%Profile{} = profile, opts \\ []) do
    today = today(opts)
    {done, pending} = profile |> list_steps() |> Enum.split_with(&LearningStep.done?/1)

    case plan(profile) do
      [] when done == [] and pending == [] ->
        {:error, :no_gaps}

      planned ->
        diff = Diff.compare(pending, planned, profile.daily_minutes, today)

        Repo.transact(fn ->
          replace_pending(profile, done, planned)
          steps = list_steps(profile)
          start = study_start(profile, today)

          put_planned_finish(
            profile,
            Progress.remaining_schedule(steps, profile.daily_minutes, start)
          )

          {:ok, %{steps: steps, diff: diff}}
        end)
    end
  end

  @doc "Lays steps out over days at the profile's daily minutes, from `:today`."
  def schedule(%Profile{daily_minutes: daily_minutes}, steps, opts \\ []) do
    Schedule.build(steps, daily_minutes, today(opts))
  end

  @doc """
  Where the profile stands on its path today.

  What is left is scheduled from today, or from tomorrow once the profile
  has studied today, so doing today's session keeps the path on track and
  a missed day shows as a day behind.
  """
  def progress(%Profile{} = profile, steps, opts \\ []) do
    planned_finish =
      case get_path(profile) do
        %LearningPath{planned_finish_on: date} -> date
        nil -> nil
      end

    start = study_start(profile, today(opts))
    Progress.check(steps, planned_finish, profile.daily_minutes, start)
  end

  @doc "The next study session on the path, or `nil` when every step is done."
  def next_session(%Profile{} = profile, steps) do
    case Enum.find(steps, &(not LearningStep.done?(&1))) do
      nil -> nil
      step -> Session.next(step, profile.daily_minutes)
    end
  end

  @doc "Sessions finished on `date` (UTC), latest first, with their skill."
  def sessions_on(%Profile{} = profile, %Date{} = date) do
    Repo.all(
      from s in sessions_on_query(profile, date),
        order_by: [desc: s.completed_at, desc: s.id],
        preload: :skill
    )
  end

  def get_session!(%Profile{id: profile_id}, id) do
    Repo.get_by!(StudySession, id: id, profile_id: profile_id)
  end

  @doc """
  Records the next session of a step as done.

  When the sessions cover the whole step, the step is finished too and the
  profile's skill is raised. Returns the session and whether the step was
  finished.
  """
  def complete_session(profile, step, opts \\ [])

  def complete_session(%Profile{} = profile, %LearningStep{completed_at: nil} = step, opts) do
    now = now(opts)
    minutes = Session.minutes(step, profile.daily_minutes)

    Repo.transact(fn ->
      session = %StudySession{
        profile_id: profile.id,
        skill_id: step.skill_id,
        level: step.level,
        minutes: minutes,
        completed_at: now
      }

      with {:ok, session} <- Repo.insert(session),
           {:ok, step} <- finish_if_covered(profile, step, minutes, now) do
        {:ok, %{session: session, step: step, step_done?: LearningStep.done?(step)}}
      end
    end)
  end

  def complete_session(_profile, %LearningStep{}, _opts), do: {:error, :step_done}

  @doc """
  Takes back a finished session. If its step had been finished, the step is
  open again and the level it gave is taken back.
  """
  def undo_session(%Profile{} = profile, %StudySession{} = session) do
    Repo.transact(fn ->
      with {:ok, session} <- Repo.delete(session),
           {:ok, _step} <- reopen_finished(profile, session) do
        {:ok, session}
      end
    end)
  end

  @doc """
  Marks a step done and raises the profile's skill to the step's level, so
  gaps and future rebuilds see the progress. The step remembers whether it
  raised the skill, and from which level.
  """
  def complete_step(profile, step, opts \\ [])

  def complete_step(%Profile{} = profile, %LearningStep{completed_at: nil} = step, opts) do
    now = now(opts)

    Repo.transact(fn ->
      with {:ok, change} <- Profiles.raise_skill_level(profile, step.skill_id, step.level) do
        {raised?, before} =
          case change do
            :unchanged -> {false, nil}
            {:raised, before} -> {true, before}
          end

        step
        |> Ecto.Changeset.change(completed_at: now, raised_skill: raised?, level_before: before)
        |> Repo.update()
      end
    end)
  end

  def complete_step(_profile, %LearningStep{} = step, _opts), do: {:ok, step}

  @doc """
  Marks a finished step as not done and takes back the level it gave, if
  finishing it raised the skill and nobody has changed the skill since.
  Its study sessions are cleared, so the step starts over.
  """
  def reopen_step(%Profile{} = profile, %LearningStep{completed_at: %DateTime{}} = step) do
    Repo.transact(fn ->
      Repo.delete_all(
        from s in StudySession,
          where:
            s.profile_id == ^profile.id and s.skill_id == ^step.skill_id and
              s.level == ^step.level
      )

      mark_open(profile, step)
    end)
  end

  def reopen_step(_profile, %LearningStep{} = step), do: {:ok, step}

  defp mark_open(profile, step) do
    with {:ok, _profile_skill} <- undo_raise(profile, step) do
      step
      |> Ecto.Changeset.change(completed_at: nil, raised_skill: false, level_before: nil)
      |> Repo.update()
    end
  end

  defp finish_if_covered(profile, step, minutes, now) do
    if step.minutes_done + minutes >= step.minutes,
      do: complete_step(profile, step, now: now),
      else: {:ok, step}
  end

  defp reopen_finished(profile, session) do
    finished =
      Repo.one(
        from s in LearningStep,
          where:
            s.profile_id == ^profile.id and s.skill_id == ^session.skill_id and
              s.level == ^session.level and not is_nil(s.completed_at),
          limit: 1
      )

    if finished, do: mark_open(profile, finished), else: {:ok, nil}
  end

  defp with_sessions(steps, profile) do
    totals =
      Repo.all(
        from s in StudySession,
          where: s.profile_id == ^profile.id,
          group_by: [s.skill_id, s.level],
          select: {{s.skill_id, s.level}, {sum(s.minutes), count(s.id)}}
      )
      |> Map.new()

    for step <- steps do
      {minutes, count} = Map.get(totals, {step.skill_id, step.level}, {0, 0})
      %{step | minutes_done: minutes, sessions_done: count}
    end
  end

  defp study_start(profile, today) do
    if Repo.exists?(sessions_on_query(profile, today)), do: Date.add(today, 1), else: today
  end

  defp sessions_on_query(profile, date) do
    from_time = DateTime.new!(date, ~T[00:00:00])
    to_time = DateTime.new!(Date.add(date, 1), ~T[00:00:00])

    from s in StudySession,
      where:
        s.profile_id == ^profile.id and s.completed_at >= ^from_time and
          s.completed_at < ^to_time
  end

  defp undo_raise(profile, %LearningStep{raised_skill: true} = step) do
    Profiles.restore_skill_level(profile, step.skill_id, step.level, step.level_before)
  end

  defp undo_raise(_profile, _step), do: {:ok, nil}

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

  defp now(opts), do: Keyword.get_lazy(opts, :now, fn -> DateTime.utc_now(:second) end)
end
