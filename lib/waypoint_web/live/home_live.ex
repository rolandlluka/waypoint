defmodule WaypointWeb.HomeLive do
  @moduledoc """
  The front door: start a path of your own, or open the demo profile.
  """

  use WaypointWeb, :live_view

  alias Waypoint.Profiles

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <section id="home" class="space-y-6 py-4 sm:py-10">
        <p class="flex items-center gap-2 text-sm font-medium text-primary">
          <.icon name="hero-academic-cap" class="size-4" /> Learning paths for developers
        </p>
        <h1 class="text-4xl font-semibold tracking-tight text-balance sm:text-5xl">
          Get from the stack you know to the one you want, one session a day.
        </h1>
        <p class="max-w-2xl text-lg opacity-80">
          Tell Waypoint what you know and where you want to go. It finds the skills you are
          missing, plans them as a path that fits your day, and hands you a short session with
          a clear finish line.
        </p>
        <div class="flex flex-col gap-3 sm:flex-row">
          <.button
            id="create-path"
            navigate={~p"/profiles/new"}
            class="btn btn-primary btn-lg"
          >
            Create my path <.icon name="hero-arrow-right" class="size-5" />
          </.button>
          <.button id="try-demo" href={~p"/demo"} class="btn btn-lg btn-ghost">
            <.icon name="hero-play" class="size-5" /> Try the demo
          </.button>
        </div>
        <p :if={@has_profiles?} class="text-sm opacity-70">
          Already started?
          <.link navigate={~p"/profiles"} id="open-profiles" class="text-primary hover:underline">
            Open your profiles
          </.link>
        </p>
      </section>

      <ol id="how-it-works" class="grid gap-4 border-t border-base-300 pt-8 sm:grid-cols-3">
        <li :for={{title, text} <- @steps} class="space-y-1">
          <p class="font-medium">{title}</p>
          <p class="text-sm opacity-70">{text}</p>
        </li>
      </ol>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Learning paths for developers")
     |> assign(:has_profiles?, Profiles.list_profiles() != [])
     |> assign(:steps, [
       {"Skills from your goal",
        "Claude reads your goal and suggests what to learn. If Claude is unavailable, rules do it, and you review either way."},
       {"A path that fits your day",
        "Milestones in a sensible order, each split into sessions as long as the minutes you have."},
       {"Progress you can see",
        "Mark a session done and the path, the finish date and your skill levels move with you."}
     ])}
  end
end
