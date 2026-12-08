defmodule WaypointWeb.SkillPicker do
  @moduledoc """
  A skill field to type into, for the forms that add a skill to a profile or
  to a goal.

  The skill graph holds about a hundred skills, too many to scan in a
  select. Typing narrows them down: exact and leading matches first, then
  names that contain the search, then skills under a parent that matches,
  so "php" also offers Laravel. Picking a skill fills a hidden `skill_id`
  input, so the form around the picker submits as before. With the field
  focused, the arrow keys move through the matches and Enter picks the
  first one. When nothing matches, the picker offers to add the search to
  the skill graph as a new skill and picks it, so a half-filled form is
  never left behind to add one.

  A LiveView calls `attach/2` on mount and `put_choices/2` whenever the
  skills on offer change. The picker keeps its state in the `:skill_picker`
  assign and handles its own events. To collect several skills instead of
  one, pass `on_pick:` to `attach/2`: each pick goes to that function and
  the field empties for the next.
  """

  use WaypointWeb, :html

  import Phoenix.LiveView, only: [attach_hook: 4]

  alias Waypoint.Taxonomy
  alias Waypoint.Taxonomy.Skill

  defstruct choices: [], query: "", picked: nil, open?: false, on_pick: nil, notice: nil

  @type t :: %__MODULE__{
          choices: [Waypoint.Taxonomy.Tree.entry()],
          query: String.t(),
          picked: Waypoint.Taxonomy.Tree.entry() | nil,
          open?: boolean(),
          notice: String.t() | nil,
          on_pick:
            (Phoenix.LiveView.Socket.t(), Waypoint.Taxonomy.Tree.entry() ->
               Phoenix.LiveView.Socket.t())
            | nil
        }

  @doc """
  Starts an empty picker and lets it handle its own events.

  ## Options

    * `:on_pick` - a function that takes the socket and a picked entry and
      returns the socket, for a picker that collects several skills
  """
  def attach(socket, opts \\ []) do
    socket
    |> assign(:skill_picker, %__MODULE__{on_pick: opts[:on_pick]})
    |> attach_hook(:skill_picker, :handle_event, &handle_event/3)
  end

  @doc """
  Sets the outline entries on offer. A search in progress is kept, and a
  picked skill that is no longer on offer is let go.
  """
  def put_choices(socket, choices) do
    update(socket, :skill_picker, fn picker ->
      picked = picker.picked && Enum.find(choices, &(&1.id == picker.picked.id))
      %{picker | choices: choices, picked: picked}
    end)
  end

  @doc "Empties the field, for example once the form has added the picked skill."
  def clear(socket) do
    update(socket, :skill_picker, &%{&1 | query: "", picked: nil, open?: false})
  end

  @doc """
  Fills in a blank `"skill_id"` when the search names a skill exactly, so a
  form sent with "Python" typed in but not picked still adds Python.
  """
  def put_skill_id(params, %__MODULE__{} = picker) do
    term = Skill.slugify(picker.query)

    with blank when blank in [nil, ""] <- params["skill_id"],
         %{id: id} <- Enum.find(picker.choices, &(&1.skill.slug == term)) do
      Map.put(params, "skill_id", to_string(id))
    else
      _ -> params
    end
  end

  @doc "Starts a new search, letting go of any picked skill."
  def search(%__MODULE__{} = picker, query) do
    %{picker | query: query, picked: nil, open?: true, notice: nil}
  end

  @doc "Picks the entry with the given id, if it is on offer."
  def pick(%__MODULE__{} = picker, id) do
    case Enum.find(picker.choices, &(to_string(&1.id) == to_string(id))) do
      nil -> picker
      entry -> %{picker | query: entry.skill.name, picked: entry, open?: false}
    end
  end

  @doc """
  The entries that match the search, best first, and the shorter name first
  among equals, so "go" offers Golang before Google Cloud. An empty search
  lists every entry in outline order.
  """
  def matches(%__MODULE__{choices: choices, query: query}) do
    case Skill.slugify(query) do
      "" ->
        choices

      term ->
        for(entry <- choices, rank = rank(entry, term), do: {rank, entry})
        |> Enum.sort_by(fn {rank, entry} -> {rank, String.length(entry.skill.name)} end)
        |> Enum.map(&elem(&1, 1))
    end
  end

  defp rank(%{skill: %{slug: slug}, path: path}, term) do
    cond do
      slug == term -> 1
      String.starts_with?(slug, term) -> 2
      String.contains?(slug, term) -> 3
      Enum.any?(path, &String.contains?(Skill.slugify(&1), term)) -> 4
      true -> nil
    end
  end

  defp handle_event("search_skills", %{"skill_search" => query}, socket) do
    {:halt, update(socket, :skill_picker, &search(&1, query))}
  end

  defp handle_event("pick_skill", %{"id" => id}, socket) do
    case pick(socket.assigns.skill_picker, id) do
      %{picked: %{} = entry, on_pick: on_pick} = picker when is_function(on_pick, 2) ->
        {:halt,
         socket
         |> assign(:skill_picker, %{picker | query: "", picked: nil})
         |> on_pick.(entry)}

      picker ->
        {:halt, assign(socket, :skill_picker, picker)}
    end
  end

  defp handle_event("create_skill", _params, socket) do
    picker = socket.assigns.skill_picker

    case Taxonomy.create_custom_skill(%{name: picker.query}) do
      {:ok, skill} ->
        entry = %{id: skill.id, skill: skill, depth: 0, path: []}
        socket = assign(socket, :skill_picker, %{picker | choices: picker.choices ++ [entry]})
        handle_event("pick_skill", %{"id" => to_string(skill.id)}, socket)

      {:error, changeset} ->
        {:halt, assign(socket, :skill_picker, %{picker | notice: create_error(changeset)})}
    end
  end

  defp handle_event("open_skills", _params, socket) do
    {:halt, update(socket, :skill_picker, &%{&1 | open?: true})}
  end

  defp handle_event("close_skills", _params, socket) do
    {:halt, update(socket, :skill_picker, &%{&1 | open?: false})}
  end

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp create_error(%{errors: errors} = changeset) do
    name = Ecto.Changeset.get_field(changeset, :name)

    case errors[:name] do
      {_message, opts} = error ->
        if opts[:constraint] == :unique,
          do: "“#{name}” is already on your list.",
          else: "The name #{translate_error(error)}."

      nil ->
        "That skill couldn't be added."
    end
  end

  @doc """
  Renders the picker, for a form's `skill_id` field or, without a field,
  for a picker that collects skills through `on_pick`.

  The ids of its parts derive from `id`: `<id>-search` for the text field,
  `<id>-options` for the list and `<id>-option-<skill id>` for each match.
  """
  attr :id, :string, required: true
  attr :field, Phoenix.HTML.FormField, default: nil, doc: "the form's skill_id field"
  attr :placeholder, :string, default: "Type to search skills"
  attr :picker, __MODULE__, required: true
  attr :label, :string, default: "Skill"

  def skill_picker(assigns) do
    # The hidden skill_id input always counts as used, so a change to another
    # field would report it missing; only a submitted form reports that.
    errors =
      case assigns.field do
        %{form: %{action: action}, errors: errors} when action != :validate -> errors
        _no_field_or_validating -> []
      end

    assigns =
      assigns
      |> assign(:errors, Enum.map(errors, &error_text/1))
      |> assign(:matches, matches(assigns.picker))
      |> assign(:browsing?, Skill.slugify(assigns.picker.query) == "")
      |> assign(:open?, assigns.picker.open? and is_nil(assigns.picker.picked))

    ~H"""
    <div
      id={@id}
      phx-hook=".SkillPicker"
      phx-click-away={@open? && "close_skills"}
      data-multiple={@picker.on_pick && "true"}
      class="group/picker fieldset mb-2"
    >
      <label for={"#{@id}-search"} class="label mb-1">{@label}</label>
      <div class="relative">
        <label class={["input w-full", @errors != [] && "input-error"]}>
          <.icon name="hero-magnifying-glass" class="size-4 shrink-0 opacity-50" />
          <input
            type="text"
            id={"#{@id}-search"}
            name="skill_search"
            value={@picker.query}
            placeholder={@placeholder}
            autocomplete="off"
            role="combobox"
            aria-autocomplete="list"
            aria-controls={"#{@id}-options"}
            aria-expanded={to_string(@open?)}
            phx-change="search_skills"
            phx-focus="open_skills"
            class="grow"
          />
          <.icon
            :if={@picker.picked}
            name="hero-check-circle"
            class="size-4 shrink-0 text-success"
          />
        </label>
        <input
          :if={@field}
          type="hidden"
          name={@field.name}
          value={@picker.picked && @picker.picked.id}
        />

        <ul
          :if={@open?}
          id={"#{@id}-options"}
          role="listbox"
          aria-label={"#{@label} matches"}
          class="absolute inset-x-0 top-full z-20 mt-1 max-h-72 overflow-y-auto rounded-box border border-base-300 bg-base-100 p-1 shadow-lg"
        >
          <li :for={{entry, index} <- Enum.with_index(@matches)} role="presentation">
            <button
              type="button"
              id={"#{@id}-option-#{entry.id}"}
              role="option"
              aria-selected="false"
              phx-click="pick_skill"
              phx-value-id={entry.id}
              data-name={entry.skill.name}
              style={@browsing? && "padding-left: #{0.75 + entry.depth}rem"}
              class={[
                "flex w-full items-baseline gap-2 rounded-field px-3 py-1.5 text-left text-sm transition hover:bg-base-200 focus:bg-base-200 focus:outline-none",
                (index == 0 and not @browsing?) && "group-has-[input:focus]/picker:bg-base-200",
                (@browsing? and entry.depth == 0) && "font-medium"
              ]}
            >
              <span>{entry.skill.name}</span>
              <span :if={not @browsing? and entry.path != []} class="truncate text-xs opacity-60">
                in {Enum.join(entry.path, " › ")}
              </span>
            </button>
          </li>
          <li :if={@matches == []} id={"#{@id}-no-match"} class="space-y-1 px-3 py-2 text-sm">
            <p class="opacity-70">No skill matches “{String.trim(@picker.query)}”.</p>
            <p :if={@picker.notice} id={"#{@id}-notice"} class="text-error">{@picker.notice}</p>
            <button
              :if={is_nil(@picker.notice)}
              type="button"
              id={"#{@id}-create"}
              role="option"
              aria-selected="false"
              phx-click="create_skill"
              data-name={String.trim(@picker.query)}
              class="-mx-2 flex items-center gap-1.5 rounded-field px-2 py-1 font-medium text-primary transition hover:bg-base-200 focus:bg-base-200 focus:outline-none"
            >
              <.icon name="hero-plus" class="size-4" />
              Add “{String.trim(@picker.query)}” as a new skill
            </button>
          </li>
        </ul>
      </div>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".SkillPicker">
      export default {
        mounted() {
          this.el.addEventListener("focusin", (e) => {
            if (e.target.name === "skill_search") e.target.select()
          })

          this.el.addEventListener("keydown", (e) => {
            const search = this.el.querySelector("input[name=skill_search]")
            const options = Array.from(this.el.querySelectorAll("[role=option]"))
            const at = options.indexOf(document.activeElement)

            if (e.key === "ArrowDown" && options.length > 0) {
              e.preventDefault()
              options[Math.min(at + 1, options.length - 1)].focus()
            } else if (e.key === "ArrowUp" && at >= 0) {
              e.preventDefault()
              at === 0 ? search.focus() : options[at - 1].focus()
            } else if (e.key === "Enter" && e.target === search && options.length > 0) {
              e.preventDefault()
              search.value = this.el.dataset.multiple ? "" : options[0].dataset.name
              options[0].click()
            } else if (e.key === "Enter" && e.target === search && this.el.dataset.multiple) {
              e.preventDefault()
            } else if (e.key === "Escape" && options.length > 0) {
              search.focus()
              this.pushEvent("close_skills", {})
            }
          })
        }
      }
    </script>
    """
  end

  defp error_text({_message, opts} = error) do
    if opts[:validation] == :required,
      do: "Pick a skill from the list",
      else: translate_error(error)
  end
end
