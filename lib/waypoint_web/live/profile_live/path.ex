defmodule WaypointWeb.ProfileLive.Path do
  @moduledoc """
  A profile's learning path and progress along it: what is done, what comes
  next, whether the finish date is slipping, and what a rebuild would change.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles}
  alias Waypoint.Paths.{Diff, Progress}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        {@profile.name}
        <:subtitle>
          <.goal_kind_badge kind={@profile.goal_kind} /> {@profile.goal}
        </:subtitle>
        <:actions>
          <.button id="build-path" variant="primary" phx-click="build">
            <.icon name="hero-arrow-path" class="size-4" />
            {if @progress.status == :empty, do: "Build path", else: "Rebuild path"}
          </.button>
        </:actions>
      </.header>

      <.profile_tabs profile={@profile} active={:path} />

      <section
        :if={@progress.status != :empty}
        id="progress"
        class="rounded-box space-y-3 border border-base-300 p-4"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <span class="font-semibold">
            {@progress.done_count} of {@progress.total_count} steps done
          </span>
          <.status_chip progress={@progress} />
        </div>
        <div class="h-2 overflow-hidden rounded-full bg-base-300">
          <div
            class="h-full rounded-full bg-primary transition-all duration-500"
            style={"width: #{Progress.percent(@progress)}%"}
          />
        </div>
        <div class="flex flex-wrap justify-between gap-2 text-sm opacity-80">
          <span>
            {format_minutes(@progress.done_minutes)} of {format_minutes(@progress.total_minutes)} studied
          </span>
          <span :if={@progress.projected_finish} id="finish-dates">
            Finish {format_date(@progress.projected_finish)}
            <span :if={@progress.planned_finish != @progress.projected_finish} class="opacity-70">
              (planned {format_date(@progress.planned_finish)})
            </span>
          </span>
        </div>
      </section>

      <section
        :if={@progress.next_step}
        id="up-next"
        class="rounded-box flex flex-wrap items-center gap-4 border border-primary/40 bg-primary/5 p-4"
      >
        <div class="min-w-0 flex-1">
          <p class="text-xs font-semibold uppercase tracking-wide text-primary">Up next</p>
          <p class="font-medium">{step_name(@progress.next_step)}</p>
          <p class="text-sm opacity-70">
            About {format_minutes(@progress.next_step.minutes)}, which is {plural(
              days_for(@progress.next_step, @profile),
              "day"
            )} at {@profile.daily_minutes} minutes a day.
          </p>
        </div>
        <.button
          id="complete-next"
          variant="primary"
          phx-click="complete"
          phx-value-id={@progress.next_step.id}
        >
          <.icon name="hero-check" class="size-4" /> Mark done
        </.button>
      </section>

      <section
        :if={match?({:changed, _}, @preview) and is_nil(@diff)}
        id="path-outdated"
        class="rounded-box space-y-2 border border-warning/40 bg-warning/5 p-4 text-sm"
      >
        <p class="font-medium">
          <.icon name="hero-exclamation-triangle" class="size-4 text-warning" />
          The goal or skills changed since this path was built. A rebuild would change:
        </p>
        <.change_summary diff={elem(@preview, 1)} />
      </section>

      <section
        :if={@diff}
        id="path-changes"
        class="rounded-box space-y-2 border border-info/40 bg-info/5 p-4 text-sm"
      >
        <div class="flex items-center justify-between">
          <p class="font-medium">
            <.icon name="hero-arrow-path" class="size-4 text-info" /> What the rebuild changed
          </p>
          <button id="dismiss-changes" phx-click="dismiss_changes" aria-label="Dismiss">
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </div>
        <.change_summary diff={@diff} />
      </section>

      <ol id="steps" phx-update="stream" class="space-y-2">
        <li id="steps-empty" class="hidden py-10 text-center text-sm opacity-70 only:block">
          No path yet. Find the skills the goal needs in Gap analysis, then build the path.
        </li>
        <li
          :for={{dom_id, entry} <- @streams.steps}
          id={dom_id}
          class={[
            "rounded-box flex items-center gap-4 border border-base-300 p-3 transition",
            entry.done? && "opacity-60"
          ]}
        >
          <button
            id={"toggle-step-#{entry.id}"}
            phx-click={if entry.done?, do: "reopen", else: "complete"}
            phx-value-id={entry.id}
            aria-label={if entry.done?, do: "Mark as not done", else: "Mark as done"}
            class={[
              "flex size-7 shrink-0 items-center justify-center rounded-full text-sm font-semibold transition",
              if(entry.done?,
                do: "bg-success text-success-content",
                else: "bg-primary/10 text-primary hover:bg-primary hover:text-primary-content"
              )
            ]}
          >
            <%= if entry.done? do %>
              <.icon name="hero-check" class="size-4" />
            <% else %>
              {entry.step.position}
            <% end %>
          </button>
          <div class="min-w-0 flex-1">
            <div class="flex flex-wrap items-center gap-x-2">
              <span class={["font-medium", entry.done? && "line-through"]}>
                {entry.step.skill.name}
              </span>
              <span class="text-sm opacity-70">to {level_label(entry.step.level)}</span>
              <span class="ml-auto text-xs opacity-60">
                {entry.when_text} · {format_minutes(entry.step.minutes)}
              </span>
            </div>
            <p :if={entry.step.note} id={"step-note-#{entry.id}"} class="mt-0.5 text-xs text-info">
              {entry.step.note}
            </p>
          </div>
        </li>
      </ol>
    </Layouts.app>
    """
  end

  attr :progress, Progress, required: true

  defp status_chip(assigns) do
    ~H"""
    <span
      id="path-status"
      class={[
        "rounded-full px-2 py-0.5 text-xs font-medium",
        case @progress.status do
          :behind -> "bg-warning/15 text-warning"
          :done -> "bg-success/15 text-success"
          _ -> "bg-info/15 text-info"
        end
      ]}
    >
      {case @progress.status do
        :behind -> "#{plural(@progress.days_behind, "day")} behind"
        :ahead -> "#{plural(-@progress.days_behind, "day")} ahead"
        :done -> "Path complete"
        _ -> "On track"
      end}
    </span>
    """
  end

  attr :diff, Diff, required: true

  defp change_summary(assigns) do
    ~H"""
    <ul class="space-y-1 pl-5">
      <li :if={@diff.added != []} class="list-disc">
        Adds {plural(length(@diff.added), "step")}: {step_names(@diff.added)}
      </li>
      <li :if={@diff.removed != []} class="list-disc">
        Drops {plural(length(@diff.removed), "step")}: {step_names(@diff.removed)}
      </li>
      <li :if={@diff.reordered?} class="list-disc">Changes the order of the remaining steps</li>
      <li class="list-disc">
        Remaining study time {format_minutes(@diff.minutes_before)} → {format_minutes(
          @diff.minutes_after
        )}
      </li>
      <li :if={@diff.finish_before != @diff.finish_after} class="list-disc">
        Finish {format_date(@diff.finish_before)} → {format_date(@diff.finish_after)}
      </li>
    </ul>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok,
     socket
     |> assign(:profile_id, id)
     |> assign(:diff, nil)
     |> load()}
  end

  @impl true
  def handle_event("build", _params, socket) do
    case Paths.build_path(socket.assigns.profile) do
      {:ok, %{steps: steps, diff: diff}} ->
        {:noreply,
         socket
         |> put_flash(:info, "Planned #{plural(length(steps), "step")}.")
         |> assign(:diff, worth_showing(diff))
         |> load()}

      {:error, :no_gaps} ->
        {:noreply,
         put_flash(socket, :error, "No gaps to close. Find the skills the goal needs first.")}
    end
  end

  def handle_event("complete", %{"id" => id}, socket) do
    step = Paths.get_step!(socket.assigns.profile, id)
    {:ok, _step} = Paths.complete_step(socket.assigns.profile, step)
    socket = load(socket)

    message =
      case socket.assigns.progress.next_step do
        nil -> "Done: #{step_name(step)}. That was the last step."
        next -> "Done: #{step_name(step)}. Next up: #{step_name(next)}."
      end

    {:noreply, put_flash(socket, :info, message)}
  end

  def handle_event("reopen", %{"id" => id}, socket) do
    step = Paths.get_step!(socket.assigns.profile, id)
    {:ok, _step} = Paths.reopen_step(socket.assigns.profile, step)

    {:noreply, socket |> put_flash(:info, "#{step_name(step)} is open again.") |> load()}
  end

  def handle_event("dismiss_changes", _params, socket) do
    {:noreply, assign(socket, :diff, nil)}
  end

  defp load(socket) do
    profile = Profiles.get_profile!(socket.assigns.profile_id)
    steps = Paths.list_steps(profile)
    progress = Paths.progress(profile, steps)
    preview = if steps == [], do: :unchanged, else: Paths.preview_rebuild(profile, steps)

    socket
    |> assign(:profile, profile)
    |> assign(:page_title, "Path · #{profile.name}")
    |> assign(:progress, progress)
    |> assign(:preview, preview)
    |> stream(:steps, entries(steps, progress), reset: true)
  end

  defp worth_showing(%Diff{minutes_before: 0}), do: nil
  defp worth_showing(diff), do: if(Diff.unchanged?(diff), do: nil, else: diff)

  defp entries(steps, progress) do
    scheduled = Map.new(progress.schedule.entries, &{&1.step.id, &1})

    for step <- steps do
      %{
        id: step.id,
        step: step,
        done?: not is_nil(step.completed_at),
        when_text: when_text(step, Map.get(scheduled, step.id))
      }
    end
  end

  defp when_text(%{completed_at: %DateTime{} = at}, _entry), do: "Done #{format_date(at)}"
  defp when_text(_step, %{first_day: 1, last_day: 1}), do: "Today"
  defp when_text(_step, %{first_day: 1, last_day: last}), do: "Today to day #{last}"
  defp when_text(_step, %{first_day: day, last_day: day}), do: "Day #{day}"
  defp when_text(_step, %{first_day: first, last_day: last}), do: "Days #{first}–#{last}"

  defp days_for(step, profile) do
    div(step.minutes + profile.daily_minutes - 1, profile.daily_minutes)
  end

  defp step_name(step), do: "#{step.skill.name} to #{level_label(step.level)}"

  defp step_names(steps) do
    {shown, hidden} = Enum.split(steps, 4)
    names = Enum.map_join(shown, ", ", &step_name/1)
    if hidden == [], do: names, else: "#{names} and #{length(hidden)} more"
  end

  defp plural(1, word), do: "1 #{word}"
  defp plural(count, word), do: "#{count} #{word}s"

  defp format_date(nil), do: "none"
  defp format_date(date_or_datetime), do: Calendar.strftime(date_or_datetime, "%b %-d, %Y")
end
