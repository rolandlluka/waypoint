defmodule WaypointWeb.ProfileLive.Path do
  @moduledoc """
  A profile's learning path: ordered steps with time estimates, laid out over
  days at the profile's daily pace.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles}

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
            {if @step_count == 0, do: "Build path", else: "Rebuild path"}
          </.button>
        </:actions>
      </.header>

      <.profile_tabs profile={@profile} active={:path} />

      <div :if={@step_count > 0} id="path-summary" class="grid grid-cols-2 gap-3 sm:grid-cols-4">
        <.stat id="stat-steps" value={@step_count} label="steps" />
        <.stat id="stat-time" value={format_minutes(@plan.total_minutes)} label="of study" />
        <.stat
          id="stat-days"
          value={@plan.days}
          label={"days at #{@profile.daily_minutes} min a day"}
        />
        <.stat
          id="stat-finish"
          value={Calendar.strftime(@plan.finishes_on, "%b %-d, %Y")}
          label="finish date"
        />
      </div>

      <ol id="steps" phx-update="stream" class="space-y-2">
        <li id="steps-empty" class="hidden py-10 text-center text-sm opacity-70 only:block">
          No path yet. Find the skills the goal needs in Gap analysis, then build the path.
        </li>
        <li
          :for={{dom_id, entry} <- @streams.steps}
          id={dom_id}
          class="rounded-box flex gap-4 border border-base-300 p-3"
        >
          <span class="flex size-7 shrink-0 items-center justify-center rounded-full bg-primary/10 text-sm font-semibold text-primary">
            {entry.step.position}
          </span>
          <div class="min-w-0 flex-1">
            <div class="flex flex-wrap items-center gap-x-2">
              <span class="font-medium">{entry.step.skill.name}</span>
              <span class="text-sm opacity-70">to {level_label(entry.step.level)}</span>
              <span class="ml-auto text-xs opacity-60">
                {day_range(entry)} · {format_minutes(entry.step.minutes)}
              </span>
            </div>
            <p
              :if={entry.step.note}
              id={"step-note-#{entry.step.id}"}
              class="mt-0.5 text-xs text-info"
            >
              {entry.step.note}
            </p>
          </div>
        </li>
      </ol>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :value, :any, required: true
  attr :label, :string, required: true

  defp stat(assigns) do
    ~H"""
    <div id={@id} class="rounded-box border border-base-300 p-3 text-center">
      <div class="text-xl font-semibold">{@value}</div>
      <div class="text-xs opacity-70">{@label}</div>
    </div>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)

    {:ok,
     socket
     |> assign(:profile, profile)
     |> assign(:page_title, "Path · #{profile.name}")
     |> load_steps(Paths.list_steps(profile))}
  end

  @impl true
  def handle_event("build", _params, socket) do
    case Paths.build_path(socket.assigns.profile) do
      {:ok, steps} ->
        {:noreply,
         socket
         |> put_flash(:info, "Planned #{length(steps)} steps.")
         |> load_steps(steps)}

      {:error, :no_gaps} ->
        {:noreply,
         put_flash(socket, :error, "No gaps to close. Find the skills the goal needs first.")}
    end
  end

  defp load_steps(socket, steps) do
    plan = Paths.schedule(socket.assigns.profile, steps)
    entries = Enum.map(plan.entries, &Map.put(&1, :id, &1.step.id))

    socket
    |> assign(:plan, plan)
    |> assign(:step_count, length(steps))
    |> stream(:steps, entries, reset: true)
  end

  defp day_range(%{first_day: day, last_day: day}), do: "Day #{day}"
  defp day_range(%{first_day: first, last_day: last}), do: "Days #{first}–#{last}"
end
