defmodule WaypointWeb.SkillLive.Index do
  @moduledoc """
  Browse the skill graph and add the skills it is missing.
  """

  use WaypointWeb, :live_view

  alias Waypoint.Taxonomy

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.header>
        Skill graph
        <:subtitle>
          {@counts.graph} skills from the starter kit, {@counts.custom} added here.
        </:subtitle>
      </.header>

      <.form
        for={@skill_form}
        id="custom-skill-form"
        phx-change="validate"
        phx-submit="save"
        class="rounded-box border border-base-300 p-4"
      >
        <p class="mb-2 text-sm font-semibold">Add a missing skill</p>
        <div class="grid gap-x-4 sm:grid-cols-2">
          <.input field={@skill_form[:name]} label="Name" placeholder="e.g. Elixir" />
          <.input
            field={@skill_form[:parent_id]}
            type="select"
            label="Parent"
            prompt="None, it's a root skill"
            options={@parent_options}
          />
        </div>
        <.button variant="primary" phx-disable-with="Adding...">Add skill</.button>
      </.form>

      <.form for={@search_form} id="skill-search" phx-change="search" phx-submit="search">
        <.input
          field={@search_form[:q]}
          type="search"
          placeholder="Search skills"
          phx-debounce="200"
          autocomplete="off"
        />
      </.form>

      <ul id="skills" phx-update="stream" class="divide-y divide-base-300">
        <li id="skills-empty" class="hidden py-6 text-center text-sm opacity-70 only:block">
          No skill matches that search.
        </li>
        <li
          :for={{dom_id, entry} <- @streams.skills}
          id={dom_id}
          class="group flex items-center gap-3 py-2"
          style={"padding-left: #{if @searching?, do: 0, else: entry.depth * 1.25}rem"}
        >
          <span class="font-medium">{entry.skill.name}</span>
          <span :if={@searching? and entry.path != []} class="text-xs opacity-60">
            in {Enum.join(entry.path, " › ")}
          </span>
          <span
            :if={entry.skill.source == :custom}
            class="rounded-full bg-primary/10 px-2 py-0.5 text-xs text-primary"
          >
            added
          </span>
          <button
            :if={entry.skill.source == :custom}
            id={"delete-skill-#{entry.id}"}
            phx-click="delete"
            phx-value-id={entry.id}
            data-confirm={"Remove #{entry.skill.name}?"}
            class="ml-auto opacity-0 transition group-hover:opacity-100 focus:opacity-100"
            aria-label={"Remove #{entry.skill.name}"}
          >
            <.icon name="hero-trash" class="size-4" />
          </button>
        </li>
      </ul>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Skill graph")
     |> assign(:query, "")
     |> assign_skill_form(Taxonomy.change_custom_skill())
     |> load_skills()}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    {:noreply, socket |> assign(:query, query) |> load_skills()}
  end

  def handle_event("validate", %{"skill" => params}, socket) do
    changeset = Taxonomy.change_custom_skill(%Taxonomy.Skill{}, params)
    {:noreply, assign_skill_form(socket, Map.put(changeset, :action, :validate))}
  end

  def handle_event("save", %{"skill" => params}, socket) do
    case Taxonomy.create_custom_skill(params) do
      {:ok, skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "Added #{skill.name} to the skill graph.")
         |> assign_skill_form(Taxonomy.change_custom_skill())
         |> load_skills()}

      {:error, changeset} ->
        {:noreply, assign_skill_form(socket, changeset)}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    skill = Taxonomy.get_skill!(id)

    case Taxonomy.delete_custom_skill(skill) do
      {:ok, _skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "Removed #{skill.name}.")
         |> load_skills()}

      {:error, :has_children} ->
        {:noreply, put_flash(socket, :error, "Remove the skills under #{skill.name} first.")}

      {:error, :in_use} ->
        {:noreply, put_flash(socket, :error, "#{skill.name} is in a profile, so it stays.")}

      {:error, :graph_skill} ->
        {:noreply, put_flash(socket, :error, "Skills from the starter kit can't be removed.")}
    end
  end

  defp load_skills(socket) do
    outline = Taxonomy.outline(socket.assigns.query)

    socket
    |> assign(:counts, Taxonomy.count_by_source())
    |> assign(:searching?, String.trim(socket.assigns.query) != "")
    |> assign(:search_form, to_form(%{"q" => socket.assigns.query}))
    |> assign(:parent_options, parent_options())
    |> stream(:skills, outline, reset: true)
  end

  defp parent_options do
    for entry <- Taxonomy.outline() do
      {String.duplicate("  ", entry.depth) <> entry.skill.name, entry.id}
    end
  end

  defp assign_skill_form(socket, changeset) do
    assign(socket, :skill_form, to_form(changeset))
  end
end
