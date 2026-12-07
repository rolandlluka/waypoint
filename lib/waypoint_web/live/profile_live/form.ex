defmodule WaypointWeb.ProfileLive.Form do
  @moduledoc """
  Creates and edits a profile's details and goal.

  Creating a profile is the first step of the guided setup, so the page
  shows the setup steps and moves on to the skills step. So does editing a
  profile that has no path yet.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles}
  alias Waypoint.Profiles.Profile

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.setup_steps :if={@setup?} profile={@profile.id && @profile} current={:goal} />

      <.header>
        {@page_title}
        <:subtitle>
          {if @live_action == :new,
            do: "Start with where you want to go. The skills you have come next.",
            else: "Who the developer is today and what they want to reach."}
        </:subtitle>
      </.header>

      <.form for={@form} id="profile-form" phx-change="validate" phx-submit="save">
        <div class="grid gap-x-4 sm:grid-cols-2">
          <.input field={@form[:name]} label="Name" placeholder="e.g. Sam" />
          <.input
            field={@form[:years_experience]}
            type="number"
            label="Years as a developer"
            min="0"
          />
        </div>

        <div class="grid gap-x-4 sm:grid-cols-3">
          <.input
            field={@form[:goal_kind]}
            type="select"
            label="Goal type"
            options={goal_kind_options()}
          />
          <div class="sm:col-span-2">
            <.input
              field={@form[:goal]}
              label="Goal"
              placeholder="e.g. Backend engineer on an Elixir team"
            />
          </div>
        </div>

        <.input
          field={@form[:goal_details]}
          type="textarea"
          label="More about the goal"
          placeholder="What the role, project or stack involves, deadlines, anything that matters."
        />
        <.input
          field={@form[:daily_minutes]}
          type="number"
          label="Minutes a day for learning"
          min="5"
          max="480"
        />

        <div class="flex gap-2">
          <.button id="save-profile" variant="primary" phx-disable-with="Saving...">
            {if @live_action == :new, do: "Continue", else: "Save profile"}
          </.button>
          <.button navigate={@return_to}>Cancel</.button>
        </div>
      </.form>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    {:ok, apply_action(socket, socket.assigns.live_action, params)}
  end

  @impl true
  def handle_event("validate", %{"profile" => params}, socket) do
    changeset = Profiles.change_profile(socket.assigns.profile, params)
    {:noreply, assign(socket, :form, to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"profile" => params}, socket) do
    save_profile(socket, socket.assigns.live_action, params)
  end

  defp apply_action(socket, :new, _params) do
    profile = %Profile{goal_kind: :stack}

    socket
    |> assign(:page_title, "Create my path")
    |> assign(:profile, profile)
    |> assign(:setup?, true)
    |> assign(:return_to, ~p"/")
    |> assign(:form, to_form(Profiles.change_profile(profile)))
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    profile = Profiles.get_profile!(id)

    socket
    |> assign(:page_title, "Edit #{profile.name}")
    |> assign(:profile, profile)
    |> assign(:setup?, not Paths.has_path?(profile))
    |> assign(:return_to, ~p"/profiles/#{profile}")
    |> assign(:form, to_form(Profiles.change_profile(profile)))
  end

  defp save_profile(socket, :new, params) do
    case Profiles.create_profile(params) do
      {:ok, profile} -> {:noreply, push_navigate(socket, to: ~p"/profiles/#{profile}")}
      error -> after_save(error, socket, nil)
    end
  end

  defp save_profile(socket, :edit, params) do
    before = socket.assigns.profile

    case Profiles.update_profile(before, params) do
      {:ok, profile} ->
        if goal_changed?(before, profile) and not socket.assigns.setup? do
          {:noreply,
           socket
           |> put_flash(:info, "Goal updated. Read it again to refresh the skills it needs.")
           |> push_navigate(to: ~p"/profiles/#{profile}/gaps")}
        else
          after_save({:ok, profile}, socket, "Profile updated.")
        end

      error ->
        after_save(error, socket, "Profile updated.")
    end
  end

  defp goal_changed?(before, profile) do
    Map.take(before, [:goal_kind, :goal, :goal_details]) !=
      Map.take(profile, [:goal_kind, :goal, :goal_details])
  end

  defp after_save({:ok, profile}, socket, message) do
    {:noreply,
     socket
     |> put_flash(:info, message)
     |> push_navigate(to: ~p"/profiles/#{profile}")}
  end

  defp after_save({:error, changeset}, socket, _message) do
    {:noreply, assign(socket, :form, to_form(changeset))}
  end
end
