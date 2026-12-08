defmodule WaypointWeb.ProfileLive.Gaps do
  @moduledoc """
  Gap analysis for a profile: the skills its goal needs, what is missing, and
  what the developer can skip because they already know it.

  Until the profile has a path this is the last setup step: the review of
  the suggested skills, whether Claude or the matcher picked them, ending
  in "Build my path". Opening it with `?read=goal` reads the goal right
  away, which is how the skills step leads here.
  """

  use WaypointWeb, :live_view

  import WaypointWeb.ProfileComponents
  import WaypointWeb.SkillPicker, only: [skill_picker: 1]

  alias Waypoint.{Gaps, LLM, Paths, Profiles, Taxonomy}
  alias Waypoint.Gaps.{Gap, GoalSkill}
  alias WaypointWeb.SkillPicker

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.setup_steps :if={@setup?} profile={@profile} current={:targets} />

      <.header>
        {@profile.name}
        <:subtitle>
          <.goal_kind_badge kind={@profile.goal_kind} /> {@profile.goal}
        </:subtitle>
        <:actions>
          <.button
            id="read-goal"
            variant={if not @setup?, do: "primary"}
            phx-click="read_goal"
            disabled={@reading_goal?}
          >
            <%= if @reading_goal? do %>
              <.icon name="hero-arrow-path" class="size-4 animate-spin" /> Reading goal...
            <% else %>
              <.icon name="hero-sparkles" class="size-4" /> Read goal with Claude
            <% end %>
          </.button>
        </:actions>
      </.header>

      <.profile_tabs :if={not @setup?} profile={@profile} active={:gaps} />

      <.goal_reading :if={@goal_reading} result={@goal_reading} />

      <div id="gap-summary" class="grid grid-cols-3 gap-3 text-center">
        <.summary_tile id="summary-missing" count={@summary.missing} label="to learn" />
        <.summary_tile id="summary-partial" count={@summary.partial} label="to improve" />
        <.summary_tile id="summary-met" count={@summary.met} label="already covered" />
      </div>

      <ul id="gaps" phx-update="stream" class="divide-y divide-base-300">
        <li id="gaps-empty" class="hidden py-8 text-center text-sm opacity-70 only:block">
          No target skills yet. Use "Read goal with Claude" or add them by hand.
        </li>
        <li :for={{dom_id, gap} <- @streams.gaps} id={dom_id} class="group py-3">
          <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
            <.status_badge status={gap.status} />
            <span class="font-medium">{gap.skill.name}</span>
            <span :if={gap.path != []} class="text-xs opacity-60">
              in {Enum.join(gap.path, " › ")}
            </span>
            <span
              :if={gap.origin == :user}
              class="rounded-full bg-base-200 px-2 py-0.5 text-xs opacity-80"
            >
              your choice
            </span>
            <span
              :if={gap.origin == :agent}
              class="rounded-full bg-primary/10 px-2 py-0.5 text-xs text-primary"
            >
              <.icon name="hero-sparkles" class="size-3" /> picked by Claude
            </span>
            <button
              id={"remove-target-#{gap.id}"}
              phx-click="remove_target"
              phx-value-id={gap.id}
              class="-m-1 ml-auto p-1 opacity-50 transition hover:opacity-100 focus:opacity-100"
              aria-label={"Remove #{gap.skill.name} from the goal"}
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </div>

          <div class="mt-1 flex flex-wrap items-center gap-x-4 gap-y-1 pl-1 text-sm">
            <span class="opacity-80">
              Has {level_text(Gap.effective_level(gap))}, needs
            </span>
            <form
              id={"target-level-form-#{gap.id}"}
              phx-change="set_target_level"
              class="[&_.fieldset]:mb-0"
            >
              <input type="hidden" name="goal_skill_id" value={gap.id} />
              <.input
                type="select"
                name="level"
                id={"target-level-#{gap.id}"}
                value={gap.target}
                options={level_options()}
                class="select select-sm w-32"
              />
            </form>
            <span :if={gap.credit} id={"credit-#{gap.id}"} class="text-xs text-success">
              <.icon name="hero-check-circle" class="size-4" />
              Covered by {elem(gap.credit, 1).name}, skip the basics
            </span>
            <span :if={gap.transfer_from != []} id={"transfer-#{gap.id}"} class="text-xs text-info">
              <.icon name="hero-arrows-right-left" class="size-4" />
              Builds on {Enum.map_join(gap.transfer_from, ", ", & &1.name)}
            </span>
          </div>

          <p :if={gap.reason} id={"reason-#{gap.id}"} class="mt-1 pl-1 text-sm italic opacity-80">
            {gap.reason}
          </p>
        </li>
      </ul>

      <.form
        for={@target_form}
        id="add-target-form"
        phx-submit="add_target"
        class="rounded-box border border-base-300 p-4"
      >
        <p class="mb-2 text-sm font-semibold">Add a skill the goal needs</p>
        <div class="grid gap-x-4 sm:grid-cols-[1fr_10rem]">
          <.skill_picker id="target-picker" field={@target_form[:skill_id]} picker={@skill_picker} />
          <.input
            field={@target_form[:level]}
            type="select"
            label="Level to reach"
            options={level_options()}
          />
        </div>
        <.button phx-disable-with="Adding...">Add target</.button>
      </.form>

      <section
        :if={@setup? and @covered? and not @reading_goal?}
        id="goal-covered"
        class="rounded-box space-y-3 border border-success/40 bg-success/5 p-4"
      >
        <div class="flex gap-3">
          <.icon name="hero-check-badge" class="size-6 shrink-0 text-success" />
          <div class="space-y-1">
            <p class="font-medium">You already cover this goal</p>
            <p class="text-sm opacity-80">
              Every skill it needs is at or above the level it asks for, so there is nothing
              to plan yet. Aim higher on these skills, or choose a goal that takes you
              somewhere new.
            </p>
          </div>
        </div>
        <div class="flex flex-col gap-2 sm:flex-row sm:justify-end">
          <.button
            :if={@raisable > 0}
            id="raise-targets"
            phx-click="raise_targets"
            phx-disable-with="Raising..."
            class="btn btn-primary w-full sm:w-auto"
          >
            <.icon name="hero-arrow-trending-up" class="size-4" /> Aim one level higher
          </.button>
          <.button
            id="choose-another-goal"
            navigate={~p"/profiles/#{@profile}/edit"}
            class={["btn w-full sm:w-auto", @raisable == 0 && "btn-primary"]}
          >
            Choose another goal
          </.button>
        </div>
      </section>

      <section
        :if={@setup? and not (@covered? and not @reading_goal?)}
        id="setup-next"
        class="rounded-box flex flex-col gap-3 border border-primary/40 bg-primary/5 p-4 sm:flex-row sm:items-center sm:justify-between"
      >
        <p class="text-sm">
          <%= cond do %>
            <% @reading_goal? -> %>
              Reading the goal. The suggestions show up above in a moment.
            <% to_learn(@summary) == 0 -> %>
              Add a skill to learn above, then build your path.
            <% true -> %>
              {plural(to_learn(@summary), "skill")} to learn. Change a level or remove what you
              don't want, then build your path.
          <% end %>
        </p>
        <.button
          id="build-my-path"
          variant="primary"
          phx-click="build_path"
          phx-disable-with="Building..."
          disabled={@reading_goal? or to_learn(@summary) == 0}
          class="btn btn-primary w-full sm:w-auto"
        >
          Build my path <.icon name="hero-arrow-right" class="size-4" />
        </.button>
      </section>
    </Layouts.app>
    """
  end

  attr :result, :map, required: true

  defp goal_reading(%{result: %{source: :agent}} = assigns) do
    ~H"""
    <div id="goal-reading" class="flex gap-3 rounded-box bg-primary/5 p-4 text-sm">
      <.icon name="hero-sparkles" class="size-5 shrink-0 text-primary" />
      <div>
        <p class="font-medium">
          Claude read the goal and {changes_text(@result)}.
        </p>
        <p :if={@result.dropped != []} id="goal-reading-dropped" class="opacity-80">
          It also named {Enum.join(@result.dropped, ", ")}, outside the skill graph, so Waypoint left {if(
            length(@result.dropped) == 1,
            do: "it",
            else: "them"
          )} out.
        </p>
      </div>
    </div>
    """
  end

  defp goal_reading(%{result: %{source: :rules}} = assigns) do
    ~H"""
    <div id="goal-reading" class="flex gap-3 rounded-box bg-warning/10 p-4 text-sm">
      <.icon name="hero-exclamation-triangle" class="size-5 shrink-0 text-warning" />
      <div>
        <p class="font-medium">
          Claude couldn't help this time: {LLM.describe_error(@result.fallback_reason)}.
        </p>
        <p id="goal-reading-fallback" class="opacity-80">
          Waypoint matched skill names in the goal and details instead and {changes_text(@result)}.
          Try Claude again later, or add skills by hand.
        </p>
      </div>
    </div>
    """
  end

  defp skills_word([_one]), do: "skill"
  defp skills_word(_many), do: "skills"

  defp changes_text(%{added: [], removed: []}), do: "kept the targets as they were"

  defp changes_text(%{added: added, removed: removed}) do
    [
      added != [] && "added #{length(added)} #{skills_word(added)}",
      removed != [] &&
        "removed #{Enum.map_join(removed, ", ", & &1.skill.name)}, which the goal no longer needs"
    ]
    |> Enum.filter(& &1)
    |> Enum.join(" and ")
  end

  attr :id, :string, required: true
  attr :count, :integer, required: true
  attr :label, :string, required: true

  defp summary_tile(assigns) do
    ~H"""
    <div id={@id} class="rounded-box border border-base-300 p-3">
      <div class="text-2xl font-semibold">{@count}</div>
      <div class="text-xs opacity-70">{@label}</div>
    </div>
    """
  end

  attr :status, :atom, required: true

  defp status_badge(assigns) do
    ~H"""
    <span class={[
      "rounded-full px-2 py-0.5 text-xs font-medium",
      case @status do
        :missing -> "bg-error/10 text-error"
        :partial -> "bg-warning/10 text-warning"
        :met -> "bg-success/10 text-success"
      end
    ]}>
      {case @status do
        :missing -> "Missing"
        :partial -> "Improve"
        :met -> "Covered"
      end}
    </span>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)

    {:ok,
     socket
     |> assign(:profile, profile)
     |> assign(:setup?, not Paths.has_path?(profile))
     |> assign(:page_title, "Gaps · #{profile.name}")
     |> assign(:reading_goal?, false)
     |> assign(:goal_reading, nil)
     |> reset_target_form()
     |> SkillPicker.attach()
     |> load_gaps()}
  end

  @impl true
  def handle_params(%{"read" => "goal"}, _uri, socket) do
    if connected?(socket) do
      {:noreply,
       socket
       |> start_reading()
       |> push_patch(to: ~p"/profiles/#{socket.assigns.profile}/gaps", replace: true)}
    else
      {:noreply, socket}
    end
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("read_goal", _params, socket) do
    {:noreply, start_reading(socket)}
  end

  def handle_event("build_path", _params, socket) do
    profile = Profiles.get_profile!(socket.assigns.profile.id)

    case Paths.build_path(profile) do
      {:ok, _path} ->
        {:noreply,
         socket
         |> put_flash(:info, "Your path is ready. Here is your first session.")
         |> push_navigate(to: ~p"/profiles/#{profile}/today")}

      {:error, :no_gaps} ->
        {:noreply, put_flash(socket, :error, "Add a skill to learn first.")}
    end
  end

  def handle_event("add_target", %{"goal_skill" => params}, socket) do
    params = SkillPicker.put_skill_id(params, socket.assigns.skill_picker)

    case Gaps.add_target(socket.assigns.profile, params) do
      {:ok, goal_skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "#{goal_skill.skill.name} is now a target.")
         |> reset_target_form()
         |> load_gaps()
         |> SkillPicker.clear()}

      {:error, changeset} ->
        {:noreply, assign(socket, :target_form, to_form(changeset))}
    end
  end

  def handle_event("raise_targets", _params, socket) do
    {:ok, count} = Gaps.raise_met_targets(socket.assigns.profile)

    {:noreply,
     socket
     |> put_flash(:info, "Raised #{plural(count, "target")} to one level above yours.")
     |> load_gaps()}
  end

  def handle_event("set_target_level", %{"goal_skill_id" => id, "level" => level}, socket) do
    goal_skill = Gaps.get_target!(socket.assigns.profile, id)

    case Gaps.update_target_level(goal_skill, %{level: level}) do
      {:ok, _goal_skill} -> {:noreply, load_gaps(socket)}
      {:error, _changeset} -> {:noreply, put_flash(socket, :error, "That level isn't valid.")}
    end
  end

  def handle_event("remove_target", %{"id" => id}, socket) do
    goal_skill = Gaps.get_target!(socket.assigns.profile, id)
    {:ok, _} = Gaps.remove_target(goal_skill)

    {:noreply,
     socket
     |> put_flash(:info, "Removed #{goal_skill.skill.name} from the goal.")
     |> load_gaps()}
  end

  @impl true
  def handle_async(:read_goal, {:ok, {:ok, result}}, socket) do
    {:noreply,
     socket
     |> assign(:reading_goal?, false)
     |> assign(:goal_reading, result)
     |> load_gaps()}
  end

  def handle_async(:read_goal, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:reading_goal?, false)
     |> put_flash(:error, "Reading the goal failed. Try again, or add skills by hand.")}
  end

  defp start_reading(socket) do
    profile = socket.assigns.profile

    socket
    |> assign(:reading_goal?, true)
    |> assign(:goal_reading, nil)
    |> start_async(:read_goal, fn -> Gaps.read_goal(profile) end)
  end

  defp to_learn(summary), do: summary.missing + summary.partial

  defp load_gaps(socket) do
    gaps = Gaps.analyze(socket.assigns.profile)
    targeted = MapSet.new(gaps, & &1.skill.id)

    summary = Gaps.summary(gaps)

    socket
    |> assign(:summary, summary)
    |> assign(:covered?, summary.met > 0 and to_learn(summary) == 0)
    |> assign(:raisable, length(Gaps.raises(gaps)))
    |> SkillPicker.put_choices(Enum.reject(Taxonomy.outline(), &MapSet.member?(targeted, &1.id)))
    |> stream(:gaps, gaps, reset: true)
  end

  defp reset_target_form(socket) do
    assign(socket, :target_form, to_form(Gaps.change_target(%GoalSkill{level: :working})))
  end

  defp level_text(nil), do: "nothing yet"
  defp level_text(level), do: String.downcase(level_label(level))
end
