defmodule WaypointWeb.HomeLive do
  @moduledoc """
  The start page and the first step of a path, on one screen: the goal, the
  skills the developer already uses and the time they have each day.

  Sending it creates the profile and opens the suggested skills for review,
  which reads the goal right away. Sam's demo is one click away for anyone
  who wants to look around first.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.SkillPicker, only: [skill_picker: 1]

  alias Waypoint.{Profiles, Taxonomy}
  alias Waypoint.Profiles.Profile
  alias WaypointWeb.SkillPicker

  @quick_picks [
    "PHP",
    "Laravel",
    "JavaScript",
    "TypeScript",
    "Python",
    "Java",
    "SQL",
    "REST API",
    "React.js",
    "Node.js"
  ]
  @minutes [10, 15, 20, 30, 45, 60, 90]
  @goal_kinds [stack: "A new stack", role: "A role", project: "A project"]
  @examples [
    {"Backend developer on an Elixir team", "role"},
    {"Build a reporting API in Python", "project"},
    {"TypeScript and React", "stack"}
  ]
  @default_name "My path"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} wide>
      <div class="grid items-start gap-8 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)] lg:gap-12">
        <.form
          for={@form}
          id="start-form"
          phx-change="change"
          phx-submit="start"
          class="space-y-7"
        >
          <div class="space-y-3">
            <p class="flex items-center gap-2 text-sm font-medium text-primary">
              <.icon name="hero-academic-cap" class="size-4" /> Learning paths for developers
            </p>
            <h1 class="text-4xl font-semibold tracking-tight text-balance sm:text-5xl">
              What do you want to learn?
            </h1>
            <p class="max-w-xl opacity-80">
              Name a goal and the skills you already use. Waypoint suggests what to learn,
              you choose, and your first session is ready.
            </p>
          </div>

          <section class="space-y-2">
            <.input
              field={@form[:goal]}
              label="My goal"
              placeholder="e.g. Backend developer on an Elixir team"
              autocomplete="off"
            />
            <p class="flex flex-wrap items-baseline gap-x-3 gap-y-1 text-sm">
              <span class="opacity-60">Try</span>
              <button
                :for={{{example, _kind}, index} <- Enum.with_index(@examples)}
                type="button"
                id={"example-#{index}"}
                phx-click="use_example"
                phx-value-index={index}
                class="text-primary hover:underline"
              >
                {example}
              </button>
            </p>
            <fieldset id="goal-kind" class="flex flex-wrap items-center gap-2 pt-1">
              <legend class="float-left mr-1 text-sm opacity-70">It is</legend>
              <label
                :for={{kind, label} <- @goal_kinds}
                id={"goal-kind-#{kind}"}
                class={[
                  "cursor-pointer rounded-full border px-3 py-1 text-sm transition has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-primary",
                  if(kind_checked?(@form, kind),
                    do: "border-primary bg-primary/10 text-primary",
                    else: "border-base-300 hover:border-primary/60"
                  )
                ]}
              >
                <input
                  type="radio"
                  name={@form[:goal_kind].name}
                  value={kind}
                  checked={kind_checked?(@form, kind)}
                  class="sr-only"
                />
                {label}
              </label>
            </fieldset>
          </section>

          <section id="known-skills" class="space-y-3">
            <div>
              <h2 class="font-medium">Skills I already use</h2>
              <p class="text-sm opacity-70">
                Waypoint skips what you know and builds on what is close. You can set levels later.
              </p>
            </div>
            <div class="flex flex-wrap gap-2">
              <button
                :for={entry <- chips(@quick, @known)}
                type="button"
                id={"known-#{entry.id}"}
                phx-click="toggle_skill"
                phx-value-id={entry.id}
                aria-pressed={to_string(known?(@known, entry))}
                class={[
                  "flex items-center gap-1.5 rounded-field border px-3 py-1.5 text-sm transition",
                  if(known?(@known, entry),
                    do: "border-primary bg-primary/10 font-medium",
                    else: "border-base-300 opacity-80 hover:border-primary/60 hover:opacity-100"
                  )
                ]}
              >
                <.icon
                  name={if known?(@known, entry), do: "hero-check", else: "hero-plus"}
                  class="size-4"
                />
                {entry.skill.name}
              </button>
            </div>
            <div class="max-w-sm">
              <.skill_picker
                id="known-picker"
                picker={@skill_picker}
                label="Something else?"
                placeholder="Search all skills"
              />
            </div>
          </section>

          <div class="grid gap-x-4 sm:grid-cols-2">
            <.input
              field={@form[:daily_minutes]}
              type="select"
              label="Time I can set aside"
              options={for minutes <- @minutes, do: {"#{minutes} minutes a day", minutes}}
            />
            <.input
              field={@form[:years_experience]}
              type="number"
              label="Years as a developer"
              min="0"
              max="60"
            />
          </div>

          <button
            :if={not @details?}
            type="button"
            id="show-details"
            phx-click="show_details"
            class="flex items-center gap-1 text-sm text-primary hover:underline"
          >
            <.icon name="hero-plus-small" class="size-4" /> Add more about the goal, or your name
          </button>
          <div :if={@details?} id="details">
            <.input
              field={@form[:goal_details]}
              type="textarea"
              label="More about the goal"
              placeholder="What the role, project or stack involves, deadlines, anything that matters."
            />
            <.input field={@form[:name]} label="Your name" placeholder={@default_name} />
          </div>

          <div class="flex flex-col gap-3 sm:flex-row">
            <.button
              id="start-path"
              variant="primary"
              phx-disable-with="Saving..."
              class="btn btn-primary btn-lg"
            >
              Review suggested skills <.icon name="hero-arrow-right" class="size-5" />
            </.button>
            <.button id="try-demo" href={~p"/demo"} class="btn btn-lg btn-ghost">
              <.icon name="hero-play" class="size-5" /> Try Sam's demo
            </.button>
          </div>
          <p :if={@has_profiles?} class="text-sm opacity-70">
            Already started?
            <.link navigate={~p"/profiles"} id="open-profiles" class="text-primary hover:underline">
              Open your paths
            </.link>
          </p>
        </.form>

        <aside id="route" class="rounded-box space-y-5 border border-base-300 p-6 lg:mt-12">
          <div>
            <h2 class="text-xl font-semibold">Your route</h2>
            <p class="text-sm opacity-70">From what you know to a first session</p>
          </div>
          <ol>
            <.route_stop id="route-start" title="Starting point" reached>
              {if @known == [],
                do: "Nothing yet, and that is fine",
                else: Enum.map_join(@known, " · ", & &1.skill.name)}
            </.route_stop>
            <.route_stop id="route-goal" title="Destination">
              {goal_text(@form)}
            </.route_stop>
            <.route_stop id="route-session" title="First session" last>
              {@form[:daily_minutes].value} minutes, with a task you can finish
            </.route_stop>
          </ol>
          <p class="border-t border-base-300 pt-4 text-sm opacity-70">
            Claude reads the goal and suggests the skills it needs. If Claude is unavailable,
            Waypoint matches skill names instead and says so. You review the list either way.
          </p>
        </aside>
      </div>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :reached, :boolean, default: false
  attr :last, :boolean, default: false
  slot :inner_block, required: true

  defp route_stop(assigns) do
    ~H"""
    <li id={@id} class="relative flex gap-4 pb-6 last:pb-0">
      <span
        :if={not @last}
        class="absolute top-5 bottom-0 left-[0.6875rem] w-px bg-base-300"
        aria-hidden="true"
      />
      <span class={[
        "relative mt-0.5 size-6 shrink-0 rounded-full border-2",
        if(@reached, do: "border-primary bg-primary", else: "border-primary bg-base-100")
      ]} />
      <div class="min-w-0">
        <p class="font-medium">{@title}</p>
        <p class="text-sm break-words opacity-70">{render_slot(@inner_block)}</p>
      </div>
    </li>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    outline = Taxonomy.outline()

    quick =
      Enum.flat_map(@quick_picks, fn name -> Enum.filter(outline, &(&1.skill.name == name)) end)

    {:ok,
     socket
     |> assign(:page_title, "What do you want to learn?")
     |> assign(:has_profiles?, Profiles.list_profiles() != [])
     |> assign(:minutes, @minutes)
     |> assign(:goal_kinds, @goal_kinds)
     |> assign(:examples, @examples)
     |> assign(:default_name, @default_name)
     |> assign(:outline, outline)
     |> assign(:quick, quick)
     |> assign(:known, [])
     |> assign(:details?, false)
     |> SkillPicker.attach(on_pick: &add_known/2)
     |> SkillPicker.put_choices(outline)
     |> assign_form(%{})}
  end

  @impl true
  def handle_event("change", %{"profile" => params}, socket) do
    {:noreply, assign_form(socket, params, action: :validate)}
  end

  def handle_event("use_example", %{"index" => index}, socket) do
    {goal, kind} = Enum.at(@examples, String.to_integer(index))
    params = Map.merge(socket.assigns.params, %{"goal" => goal, "goal_kind" => kind})
    {:noreply, assign_form(socket, params)}
  end

  def handle_event("toggle_skill", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.outline, &(to_string(&1.id) == id)) do
      nil -> {:noreply, socket}
      entry -> {:noreply, put_known(socket, toggle(socket.assigns.known, entry))}
    end
  end

  def handle_event("show_details", _params, socket) do
    {:noreply, assign(socket, :details?, true)}
  end

  def handle_event("start", %{"profile" => params}, socket) do
    params = Map.update(params, "name", @default_name, &default_name/1)
    skill_ids = Enum.map(socket.assigns.known, & &1.id)

    case Profiles.create_profile_with_skills(params, skill_ids) do
      {:ok, profile} ->
        {:noreply, push_navigate(socket, to: ~p"/profiles/#{profile}/gaps?read=goal")}

      {:error, %Ecto.Changeset{data: %Profile{}} = changeset} ->
        {:noreply, socket |> assign(:details?, true) |> assign(:form, to_form(changeset))}

      {:error, _skill_changeset} ->
        {:noreply, put_flash(socket, :error, "One of those skills couldn't be saved. Try again.")}
    end
  end

  defp add_known(socket, entry) do
    if known?(socket.assigns.known, entry) do
      socket
    else
      socket
      |> update(:outline, &if(known?(&1, entry), do: &1, else: &1 ++ [entry]))
      |> put_known(socket.assigns.known ++ [entry])
    end
  end

  defp put_known(socket, known) do
    socket
    |> assign(:known, known)
    |> SkillPicker.put_choices(Enum.reject(socket.assigns.outline, &known?(known, &1)))
  end

  defp toggle(known, entry) do
    if known?(known, entry),
      do: Enum.reject(known, &(&1.id == entry.id)),
      else: known ++ [entry]
  end

  defp known?(known, entry), do: Enum.any?(known, &(&1.id == entry.id))

  defp chips(quick, known), do: quick ++ Enum.reject(known, &known?(quick, &1))

  defp assign_form(socket, params, opts \\ []) do
    changeset = Profiles.change_profile(%Profile{goal_kind: :stack, daily_minutes: 30}, params)

    socket
    |> assign(:params, params)
    |> assign(:form, to_form(changeset, opts))
  end

  defp kind_checked?(form, kind), do: to_string(form[:goal_kind].value) == to_string(kind)

  defp goal_text(form) do
    case form[:goal].value do
      goal when is_binary(goal) and goal != "" -> String.trim(goal)
      _no_goal -> "Your goal"
    end
  end

  defp default_name(name) do
    if String.trim(name) == "", do: @default_name, else: name
  end
end
