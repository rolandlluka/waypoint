defmodule WaypointWeb.ProfileLive.Index do
  @moduledoc """
  Lists developer profiles.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Profiles
        <:subtitle>
          Each profile is a developer, the skills they have and where they want to go.
        </:subtitle>
        <:actions>
          <.button variant="primary" navigate={~p"/profiles/new"} id="new-profile">
            <.icon name="hero-plus" class="size-4" /> New profile
          </.button>
        </:actions>
      </.header>

      <div id="profiles" phx-update="stream" class="grid gap-3">
        <p id="profiles-empty" class="hidden py-10 text-center text-sm opacity-70 only:block">
          No profiles yet. Create one to start a learning path.
        </p>
        <.link
          :for={{dom_id, profile} <- @streams.profiles}
          id={dom_id}
          navigate={
            if profile.id in @with_path,
              do: ~p"/profiles/#{profile}/today",
              else: ~p"/profiles/#{profile}"
          }
          class="rounded-box block border border-base-300 p-4 transition hover:border-primary hover:shadow-sm"
        >
          <div class="flex items-center justify-between gap-4">
            <span class="font-semibold">{profile.name}</span>
            <span class="text-xs opacity-60">
              {length(profile.skills)} skills · {profile.years_experience} years
            </span>
          </div>
          <div class="mt-1 flex items-center gap-2 text-sm">
            <.goal_kind_badge kind={profile.goal_kind} />
            <span class="opacity-80">{profile.goal}</span>
          </div>
        </.link>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Profiles")
     |> assign(:with_path, Paths.profile_ids_with_steps())
     |> stream(:profiles, Profiles.list_profiles())}
  end
end
