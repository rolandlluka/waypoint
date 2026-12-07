defmodule WaypointWeb.ProfileComponents do
  @moduledoc """
  Small pieces of UI shared by the profile pages.
  """

  use WaypointWeb, :html

  alias Waypoint.Profiles.{Profile, ProfileSkill}

  @goal_kind_labels %{role: "Role", project: "Project", stack: "New stack"}

  attr :profile, :map, required: true
  attr :active, :atom, values: [:profile, :gaps, :path], required: true

  def profile_tabs(assigns) do
    ~H"""
    <nav id="profile-tabs" class="flex gap-1 border-b border-base-300 text-sm">
      <.tab navigate={~p"/profiles/#{@profile}"} active={@active == :profile}>Profile</.tab>
      <.tab navigate={~p"/profiles/#{@profile}/gaps"} active={@active == :gaps}>
        Gap analysis
      </.tab>
      <.tab navigate={~p"/profiles/#{@profile}/path"} active={@active == :path}>
        Learning path
      </.tab>
    </nav>
    """
  end

  attr :navigate, :string, required: true
  attr :active, :boolean, default: false
  slot :inner_block, required: true

  defp tab(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      class={[
        "-mb-px border-b-2 px-3 py-2 transition",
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
