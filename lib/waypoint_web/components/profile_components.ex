defmodule WaypointWeb.ProfileComponents do
  @moduledoc """
  Small pieces of UI shared by the profile pages.
  """

  use Phoenix.Component

  alias Waypoint.Profiles.{Profile, ProfileSkill}

  @goal_kind_labels %{role: "Role", project: "Project", stack: "New stack"}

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
