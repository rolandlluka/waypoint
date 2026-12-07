defmodule WaypointWeb.ProfileLive.Today do
  @moduledoc """
  The daily loop: today's study session with a clear finish line, how the
  schedule stands, and the roadmap of milestones beside it.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles}
  alias Waypoint.Paths.{LearningStep, Progress, Session}

  @roadmap_size 5

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} wide>
      <div class="space-y-2">
        <p class="flex items-center gap-2 text-sm opacity-70">
          {@profile.name} <.goal_kind_badge kind={@profile.goal_kind} />
        </p>
        <h1 class="text-3xl font-semibold tracking-tight text-balance sm:text-4xl">
          {@profile.goal}
        </h1>
        <p :if={@progress.status != :empty} id="today-summary" class="text-sm opacity-80">
          {@profile.daily_minutes} min per day · <.pace progress={@progress} />
        </p>
      </div>

      <.profile_tabs profile={@profile} active={:today} />

      <section
        :if={@progress.status == :empty}
        id="today-empty"
        class="rounded-box space-y-3 border border-base-300 p-6 text-center"
      >
        <p class="font-medium">No path yet</p>
        <p class="text-sm opacity-70">
          Review the skills the goal needs and build the path. The first session shows up here.
        </p>
        <.button id="finish-setup" variant="primary" navigate={~p"/profiles/#{@profile}/gaps"}>
          Review skills to learn
        </.button>
      </section>

      <div
        :if={@progress.status != :empty}
        class="grid items-start gap-6 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]"
      >
        <%= cond do %>
          <% @progress.status == :done -> %>
            <.path_complete profile={@profile} sessions={@studied_today} finished={@finished} />
          <% @studied_today != [] and not @keep_going? -> %>
            <.done_today
              sessions={@studied_today}
              next={@session}
              finished={@finished}
              progress={@progress}
            />
          <% true -> %>
            <.session_card session={@session} progress={@progress} />
        <% end %>

        <.roadmap profile={@profile} progress={@progress} milestones={@milestones} />
      </div>
    </Layouts.app>
    """
  end

  attr :progress, Progress, required: true

  defp pace(assigns) do
    ~H"""
    <span id="today-pace" class={@progress.status == :behind && "font-medium text-warning"}>
      {case @progress.status do
        :behind -> "#{plural(@progress.days_behind, "day")} behind"
        :ahead -> "#{plural(-@progress.days_behind, "day")} ahead"
        :done -> "Path complete"
        _ -> "On track"
      end}
    </span>
    """
  end

  attr :progress, Progress, required: true

  defp finish_line(assigns) do
    ~H"""
    <p :if={@progress.projected_finish} id="finish-line" class="text-sm opacity-70">
      <%= if @progress.status == :behind do %>
        Schedule updated: you now finish {format_date(@progress.projected_finish)},
        planned {format_date(@progress.planned_finish)}.
      <% else %>
        At this pace you finish {format_date(@progress.projected_finish)}.
      <% end %>
    </p>
    """
  end

  attr :session, Session, required: true
  attr :progress, Progress, required: true

  defp session_card(assigns) do
    ~H"""
    <section
      id="session"
      class="rounded-box space-y-4 border border-base-300 border-t-4 border-t-primary bg-base-100 p-5 shadow-sm sm:p-6"
    >
      <div class="flex items-center justify-between gap-3">
        <h2 class="font-semibold">Today's session</h2>
        <span
          id="session-minutes"
          class="flex items-center gap-1 rounded-full bg-primary/10 px-2.5 py-1 text-sm text-primary"
        >
          <.icon name="hero-clock" class="size-4" /> {@session.minutes} min
        </span>
      </div>

      <div class="space-y-2">
        <p id="session-milestone" class="text-sm opacity-70">
          {step_name(@session.step)} · session {@session.number} of {@session.total}
        </p>
        <p id="session-title" class="text-2xl font-semibold tracking-tight">{@session.title}</p>
        <p id="session-task" class="opacity-90">{@session.task}</p>
      </div>

      <div id="session-done-when" class="border-l-2 border-base-300 pl-4">
        <p class="font-medium">Done when</p>
        <p class="opacity-90">{@session.done_when}</p>
      </div>

      <.button
        id="complete-session"
        variant="primary"
        phx-click="complete_session"
        phx-value-id={@session.step.id}
        phx-disable-with="Saving..."
        class="btn btn-primary w-full sm:w-auto"
      >
        <.icon name="hero-check" class="size-4" /> Mark session done
      </.button>

      <.finish_line progress={@progress} />
    </section>
    """
  end

  attr :sessions, :list, required: true
  attr :next, :any, required: true
  attr :finished, :any, required: true
  attr :progress, Progress, required: true

  defp done_today(assigns) do
    assigns = assign(assigns, :latest, hd(assigns.sessions))

    ~H"""
    <section
      id="done-today"
      class="rounded-box space-y-4 border border-success/40 bg-success/5 p-5 sm:p-6"
    >
      <div class="flex items-start gap-3">
        <span class="flex size-9 shrink-0 items-center justify-center rounded-full bg-success/15 text-success">
          <.icon name="hero-check" class="size-5" />
        </span>
        <div class="space-y-1">
          <h2 class="text-lg font-semibold">Done for today</h2>
          <p class="text-sm opacity-80">
            You studied {Enum.sum_by(@sessions, & &1.minutes)} minutes today.
          </p>
          <.milestone_done finished={@finished} />
        </div>
      </div>

      <div :if={@next} id="next-session" class="rounded-box bg-base-100 p-4 text-sm">
        <p class="opacity-70">Next session · {@next.minutes} min</p>
        <p class="font-medium">{@next.title}</p>
        <p class="opacity-70">{step_name(@next.step)}</p>
      </div>

      <.finish_line progress={@progress} />

      <div class="flex flex-wrap gap-2">
        <.button :if={@next} id="keep-going" phx-click="keep_going">
          Start the next session now
        </.button>
        <.undo_button session={@latest} />
      </div>
    </section>
    """
  end

  attr :profile, :map, required: true
  attr :sessions, :list, required: true
  attr :finished, :any, required: true

  defp path_complete(assigns) do
    ~H"""
    <section
      id="path-complete"
      class="rounded-box space-y-3 border border-success/40 bg-success/5 p-6"
    >
      <h2 class="text-lg font-semibold">Path complete</h2>
      <.milestone_done finished={@finished} />
      <p class="text-sm opacity-80">
        Every milestone is done. Check the gaps again or set a new goal to keep going.
      </p>
      <div class="flex flex-wrap gap-2">
        <.button navigate={~p"/profiles/#{@profile}/gaps"}>Review the gaps</.button>
        <.undo_button :if={@sessions != []} session={hd(@sessions)} />
      </div>
    </section>
    """
  end

  attr :finished, :any, required: true

  defp milestone_done(assigns) do
    ~H"""
    <p :if={@finished && @finished.step_done?} id="milestone-done" class="text-sm font-medium">
      Milestone complete: {@finished.step.skill.name} is now {level_label(@finished.step.level)} in your profile.
    </p>
    """
  end

  attr :session, :map, required: true

  defp undo_button(assigns) do
    ~H"""
    <button
      id="undo-session"
      phx-click="undo_session"
      phx-value-id={@session.id}
      class="btn btn-ghost"
    >
      <.icon name="hero-arrow-uturn-left" class="size-4" /> Undo last session
    </button>
    """
  end

  attr :profile, :map, required: true
  attr :progress, Progress, required: true
  attr :milestones, :list, required: true

  defp roadmap(assigns) do
    ~H"""
    <section id="roadmap" class="rounded-box space-y-4 border border-base-300 p-5 sm:p-6">
      <div class="flex flex-wrap items-baseline justify-between gap-2">
        <h2 class="font-semibold">Roadmap</h2>
        <p id="roadmap-count" class="text-sm opacity-70">
          {@progress.done_count} of {@progress.total_count} milestones complete
        </p>
      </div>
      <div class="h-1.5 overflow-hidden rounded-full bg-base-300">
        <div
          class="h-full rounded-full bg-primary transition-all duration-500"
          style={"width: #{Progress.percent(@progress)}%"}
        />
      </div>
      <ol class="divide-y divide-base-300">
        <li
          :for={milestone <- @milestones}
          id={"milestone-#{milestone.step.id}"}
          class="flex items-center gap-3 py-3"
        >
          <span class={[
            "flex size-8 shrink-0 items-center justify-center rounded-full",
            case milestone.state do
              :done -> "bg-success/15 text-success"
              :current -> "bg-primary/15 text-primary"
              :upcoming -> "border border-base-300 opacity-60"
            end
          ]}>
            <.icon
              name={
                case milestone.state do
                  :done -> "hero-check"
                  :current -> "hero-play"
                  :upcoming -> "hero-arrow-right"
                end
              }
              class="size-4"
            />
          </span>
          <div class="min-w-0">
            <p class="truncate font-medium">{step_name(milestone.step)}</p>
            <p class="text-sm opacity-70">{milestone.detail}</p>
          </div>
        </li>
      </ol>
      <.link
        navigate={~p"/profiles/#{@profile}/path"}
        class="inline-flex items-center gap-1 text-sm text-primary hover:underline"
      >
        See the whole path <.icon name="hero-arrow-right" class="size-3" />
      </.link>
    </section>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok,
     socket
     |> assign(:profile_id, id)
     |> assign(:keep_going?, false)
     |> assign(:finished, nil)
     |> load()}
  end

  @impl true
  def handle_event("complete_session", %{"id" => id}, socket) do
    profile = socket.assigns.profile
    step = Paths.get_step!(profile, id)

    case Paths.complete_session(profile, step) do
      {:ok, finished} ->
        {:noreply,
         socket
         |> assign(:finished, finished)
         |> assign(:keep_going?, false)
         |> load()}

      {:error, :step_done} ->
        {:noreply, socket |> put_flash(:info, "That milestone is already done.") |> load()}
    end
  end

  def handle_event("undo_session", %{"id" => id}, socket) do
    profile = socket.assigns.profile
    {:ok, _session} = Paths.undo_session(profile, Paths.get_session!(profile, id))

    {:noreply,
     socket
     |> assign(:finished, nil)
     |> put_flash(:info, "Session undone.")
     |> load()}
  end

  def handle_event("keep_going", _params, socket) do
    {:noreply, assign(socket, :keep_going?, true)}
  end

  defp load(socket) do
    profile = Profiles.get_profile!(socket.assigns.profile_id)
    steps = Paths.list_steps(profile)
    progress = Paths.progress(profile, steps)

    socket
    |> assign(:profile, profile)
    |> assign(:page_title, "Today · #{profile.name}")
    |> assign(:progress, progress)
    |> assign(:session, Paths.next_session(profile, steps))
    |> assign(:studied_today, Paths.sessions_on(profile, Date.utc_today()))
    |> assign(:milestones, milestones(steps, profile.daily_minutes))
  end

  defp milestones(steps, daily_minutes) do
    current = Enum.find_index(steps, &(not LearningStep.done?(&1))) || length(steps)

    steps
    |> Enum.with_index()
    |> Enum.drop(max(current - 1, 0))
    |> Enum.take(@roadmap_size)
    |> Enum.map(fn {step, index} -> milestone(step, index == current, daily_minutes) end)
  end

  defp milestone(step, current?, daily_minutes) do
    sessions = Session.count(step, daily_minutes)

    cond do
      LearningStep.done?(step) ->
        %{step: step, state: :done, detail: "Complete"}

      current? and step.sessions_done > 0 ->
        %{
          step: step,
          state: :current,
          detail: "In progress · #{step.sessions_done} of #{sessions} sessions"
        }

      current? ->
        %{step: step, state: :current, detail: "Up now · #{plural(sessions, "session")}"}

      true ->
        %{step: step, state: :upcoming, detail: "Upcoming · #{plural(sessions, "session")}"}
    end
  end
end
