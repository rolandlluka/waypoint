defmodule WaypointWeb.ProfileLive.Show do
  @moduledoc """
  A developer's profile: their goal and the skills they have, with levels
  that can be changed in place.

  Until the profile has a path this is the second setup step, and it leads
  on to the skills the goal needs.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents

  alias Waypoint.{Paths, Profiles, Taxonomy}
  alias Waypoint.Profiles.ProfileSkill

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.setup_steps :if={@setup?} profile={@profile} current={:skills} />

      <.header>
        {@profile.name}
        <:subtitle>
          {@profile.years_experience} years as a developer · {@profile.daily_minutes} minutes a day for learning
        </:subtitle>
        <:actions>
          <.button navigate={~p"/profiles/#{@profile}/edit"} id="edit-profile">
            <.icon name="hero-pencil-square" class="size-4" /> Edit
          </.button>
          <.button
            id="delete-profile"
            phx-click="delete"
            data-confirm={"Delete #{@profile.name} and their learning data?"}
          >
            <.icon name="hero-trash" class="size-4" />
          </.button>
        </:actions>
      </.header>

      <.profile_tabs :if={not @setup?} profile={@profile} active={:profile} />

      <section id="goal" class="rounded-box border border-base-300 p-4">
        <div class="flex items-center gap-2">
          <.goal_kind_badge kind={@profile.goal_kind} />
          <h2 class="font-semibold">{@profile.goal}</h2>
        </div>
        <p :if={@profile.goal_details} class="mt-2 whitespace-pre-line text-sm opacity-80">
          {@profile.goal_details}
        </p>
      </section>

      <section class="space-y-3">
        <h2 class="font-semibold">
          {if @setup?, do: "Skills you already know", else: "Current skills"}
          <span class="opacity-60">({@skill_count})</span>
        </h2>
        <p :if={@setup?} class="text-sm opacity-70">
          Add each with a level. Waypoint skips what you already cover and builds on what is close.
        </p>

        <.form
          for={@skill_form}
          id="add-skill-form"
          phx-change="validate_skill"
          phx-submit="add_skill"
          class="rounded-box border border-base-300 p-4"
        >
          <div class="grid gap-x-4 sm:grid-cols-[1fr_10rem_6rem]">
            <.input
              field={@skill_form[:skill_id]}
              type="select"
              label="Skill"
              prompt="Pick a skill"
              options={@skill_options}
            />
            <.input
              field={@skill_form[:level]}
              type="select"
              label="Level"
              options={level_options()}
            />
            <.input field={@skill_form[:years]} type="number" label="Years" min="0" />
          </div>
          <.button
            id="add-skill"
            variant={if not @setup?, do: "primary"}
            phx-disable-with="Adding..."
          >
            Add skill
          </.button>
          <.link navigate={~p"/skills"} class="ml-3 text-sm opacity-70 hover:text-primary">
            Missing from the list? Add it to the skill graph.
          </.link>
        </.form>

        <ul id="profile_skills" phx-update="stream" class="divide-y divide-base-300">
          <li id="profile_skills-empty" class="hidden py-6 text-center text-sm opacity-70 only:block">
            No skills yet. Add the ones this developer already has.
          </li>
          <li
            :for={{dom_id, profile_skill} <- @streams.profile_skills}
            id={dom_id}
            class="group flex flex-wrap items-center gap-x-4 gap-y-1 py-2"
          >
            <span class="min-w-40 font-medium">{profile_skill.skill.name}</span>
            <.level_meter level={profile_skill.level} />
            <form
              id={"level-form-#{profile_skill.id}"}
              phx-change="set_level"
              class="[&_.fieldset]:mb-0"
            >
              <input type="hidden" name="profile_skill_id" value={profile_skill.id} />
              <.input
                type="select"
                name="level"
                id={"level-#{profile_skill.id}"}
                value={profile_skill.level}
                options={level_options()}
                class="select select-sm w-32"
              />
            </form>
            <span :if={profile_skill.years} class="text-xs opacity-60">
              {profile_skill.years} {if profile_skill.years == 1, do: "year", else: "years"}
            </span>
            <button
              id={"remove-skill-#{profile_skill.id}"}
              phx-click="remove_skill"
              phx-value-id={profile_skill.id}
              class="-m-1 ml-auto p-1 opacity-50 transition hover:opacity-100 focus:opacity-100"
              aria-label={"Remove #{profile_skill.skill.name}"}
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </li>
        </ul>
      </section>

      <section
        :if={@setup?}
        id="setup-next"
        class="rounded-box flex flex-col gap-3 border border-primary/40 bg-primary/5 p-4 sm:flex-row sm:items-center sm:justify-between"
      >
        <p class="text-sm">
          Next, Waypoint reads your goal and suggests the skills it needs.
          <span class="opacity-70">Starting from scratch is fine too.</span>
        </p>
        <.button
          id="continue-setup"
          variant="primary"
          navigate={~p"/profiles/#{@profile}/gaps?read=goal"}
          class="btn btn-primary w-full sm:w-auto"
        >
          Suggest skills to learn <.icon name="hero-arrow-right" class="size-4" />
        </.button>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)

    {:ok,
     socket
     |> assign(:profile, profile)
     |> assign(:setup?, not Paths.has_path?(profile))
     |> assign_skill_form(Profiles.change_profile_skill(%ProfileSkill{level: :working}))
     |> load_skills()}
  end

  @impl true
  def handle_event("validate_skill", %{"profile_skill" => params}, socket) do
    changeset = Profiles.change_profile_skill(%ProfileSkill{}, params)
    {:noreply, assign_skill_form(socket, changeset, action: :validate)}
  end

  def handle_event("add_skill", %{"profile_skill" => params}, socket) do
    case Profiles.add_skill(socket.assigns.profile, params) do
      {:ok, profile_skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "Added #{profile_skill.skill.name}.")
         |> assign_skill_form(Profiles.change_profile_skill(%ProfileSkill{level: :working}))
         |> load_skills()}

      {:error, changeset} ->
        {:noreply, assign_skill_form(socket, changeset)}
    end
  end

  def handle_event("set_level", %{"profile_skill_id" => id, "level" => level}, socket) do
    profile_skill = Profiles.get_profile_skill!(socket.assigns.profile, id)

    case Profiles.update_skill(profile_skill, %{level: level}) do
      {:ok, _profile_skill} ->
        {:noreply, load_skills(socket)}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "That level isn't valid.")}
    end
  end

  def handle_event("remove_skill", %{"id" => id}, socket) do
    profile_skill = Profiles.get_profile_skill!(socket.assigns.profile, id)
    {:ok, _} = Profiles.remove_skill(profile_skill)

    {:noreply,
     socket
     |> put_flash(:info, "Removed #{profile_skill.skill.name}.")
     |> load_skills()}
  end

  def handle_event("delete", _params, socket) do
    {:ok, profile} = Profiles.delete_profile(socket.assigns.profile)

    {:noreply,
     socket
     |> put_flash(:info, "Deleted #{profile.name}.")
     |> push_navigate(to: ~p"/profiles")}
  end

  defp load_skills(socket) do
    profile = Profiles.get_profile!(socket.assigns.profile.id)
    owned = MapSet.new(profile.skills, & &1.skill_id)

    skill_options =
      for entry <- Taxonomy.outline(), not MapSet.member?(owned, entry.id) do
        {String.duplicate("  ", entry.depth) <> entry.skill.name, entry.id}
      end

    socket
    |> assign(:profile, profile)
    |> assign(:page_title, profile.name)
    |> assign(:skill_count, length(profile.skills))
    |> assign(:skill_options, skill_options)
    |> stream(:profile_skills, profile.skills, reset: true)
  end

  defp assign_skill_form(socket, changeset, opts \\ []) do
    assign(socket, :skill_form, to_form(changeset, opts))
  end
end
