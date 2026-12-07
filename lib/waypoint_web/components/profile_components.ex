defmodule WaypointWeb.ProfileComponents do
  @moduledoc """
  Small pieces of UI shared by the profile pages.
  """

  use WaypointWeb, :html

  alias Waypoint.Profiles.{Profile, ProfileSkill}

  @goal_kind_labels %{role: "Role", project: "Project", stack: "New stack"}

  attr :profile, :map, required: true
  attr :active, :atom, values: [:today, :profile, :gaps, :path], required: true

  def profile_tabs(assigns) do
    ~H"""
    <nav
      id="profile-tabs"
      class="grid grid-cols-4 border-b border-base-300 text-sm sm:flex sm:gap-1"
    >
      <.tab navigate={~p"/profiles/#{@profile}/today"} active={@active == :today}>Today</.tab>
      <.tab navigate={~p"/profiles/#{@profile}"} active={@active == :profile}>Profile</.tab>
      <.tab navigate={~p"/profiles/#{@profile}/gaps"} active={@active == :gaps}>
        <span class="sm:hidden">Gaps</span><span class="hidden sm:inline">Gap analysis</span>
      </.tab>
      <.tab navigate={~p"/profiles/#{@profile}/path"} active={@active == :path}>
        <span class="sm:hidden">Path</span><span class="hidden sm:inline">Learning path</span>
      </.tab>
    </nav>
    """
  end

  @setup_steps [goal: "Your goal", skills: "Skills you know", targets: "Skills to learn"]

  @doc """
  Where a new profile is in getting to its first session. Shown instead of
  the tabs until the profile has a path; finished steps link back.
  """
  attr :profile, :map, default: nil
  attr :current, :atom, values: Keyword.keys(@setup_steps), required: true

  def setup_steps(assigns) do
    current = Enum.find_index(@setup_steps, &(elem(&1, 0) == assigns.current))

    steps =
      for {{key, label}, index} <- Enum.with_index(@setup_steps ++ [session: "First session"]) do
        state =
          cond do
            index < current -> :done
            index == current -> :current
            true -> :upcoming
          end

        href = if state == :done, do: setup_href(key, assigns.profile)
        %{key: key, label: label, number: index + 1, state: state, href: href}
      end

    assigns = assign(assigns, :steps, steps)

    ~H"""
    <ol
      id="setup-steps"
      class="grid grid-cols-4 gap-2 border-b border-base-300 pb-3 text-xs sm:text-sm"
    >
      <li
        :for={step <- @steps}
        id={"setup-step-#{step.key}"}
        aria-current={step.state == :current && "step"}
      >
        <.link
          :if={step.href}
          navigate={step.href}
          class="flex flex-col gap-1 transition hover:text-primary sm:flex-row sm:items-center sm:gap-2"
        >
          <.setup_number step={step} /> {step.label}
        </.link>
        <span
          :if={!step.href}
          class={[
            "flex flex-col gap-1 sm:flex-row sm:items-center sm:gap-2",
            step.state == :current && "font-medium text-primary",
            step.state == :upcoming && "opacity-60"
          ]}
        >
          <.setup_number step={step} /> {step.label}
        </span>
      </li>
    </ol>
    """
  end

  attr :step, :map, required: true

  defp setup_number(assigns) do
    ~H"""
    <span class={[
      "flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-semibold",
      case @step.state do
        :done -> "bg-success/15 text-success"
        :current -> "bg-primary text-primary-content"
        :upcoming -> "border border-base-300"
      end
    ]}>
      <%= if @step.state == :done do %>
        <.icon name="hero-check" class="size-3.5" />
      <% else %>
        {@step.number}
      <% end %>
    </span>
    """
  end

  defp setup_href(_key, nil), do: nil
  defp setup_href(:goal, profile), do: ~p"/profiles/#{profile}/edit"
  defp setup_href(:skills, profile), do: ~p"/profiles/#{profile}"
  defp setup_href(:targets, profile), do: ~p"/profiles/#{profile}/gaps"

  attr :navigate, :string, required: true
  attr :active, :boolean, default: false
  slot :inner_block, required: true

  defp tab(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      class={[
        "-mb-px border-b-2 px-2 py-2.5 text-center transition sm:px-3 sm:py-2",
        if(@active,
          do: "border-primary font-medium text-primary",
          else: "border-transparent opacity-70 hover:opacity-100"
        )
      ]}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  attr :kind, :atom, required: true

  def goal_kind_badge(assigns) do
    ~H"""
    <span class="rounded-full bg-primary/10 px-2 py-0.5 text-xs font-medium text-primary">
      {goal_kind_label(@kind)}
    </span>
    """
  end

  def goal_kind_label(kind), do: Map.fetch!(@goal_kind_labels, kind)

  def goal_kind_options do
    for kind <- Profile.goal_kinds(), do: {goal_kind_label(kind), kind}
  end

  def level_label(level), do: level |> Atom.to_string() |> String.capitalize()

  @doc "Formats minutes as `45m`, `2h` or `1h 30m`."
  def format_minutes(minutes) when minutes < 60, do: "#{minutes}m"

  def format_minutes(minutes) do
    case {div(minutes, 60), rem(minutes, 60)} do
      {hours, 0} -> "#{hours}h"
      {hours, rest} -> "#{hours}h #{rest}m"
    end
  end

  @doc "A step as `Elixir to Beginner`. The step needs its `skill` loaded."
  def step_name(step), do: "#{step.skill.name} to #{level_label(step.level)}"

  def plural(1, word), do: "1 #{word}"
  def plural(count, word), do: "#{count} #{word}s"

  def format_date(nil), do: "none"
  def format_date(date_or_datetime), do: Calendar.strftime(date_or_datetime, "%b %-d, %Y")

  def level_options do
    for level <- ProfileSkill.levels(), do: {level_label(level), level}
  end

  attr :level, :atom, required: true

  def level_meter(assigns) do
    assigns = assign(assigns, :rank, ProfileSkill.rank(assigns.level))

    ~H"""
    <span class="flex gap-0.5" aria-label={level_label(@level)}>
      <span
        :for={step <- 1..5}
        class={["h-1.5 w-4 rounded-full", if(step <= @rank, do: "bg-primary", else: "bg-base-300")]}
      />
    </span>
    """
  end
end
