defmodule Waypoint.Demo do
  @moduledoc """
  Sam, the demo profile: a PHP and Laravel developer moving to Elixir, five
  days into a path with the first milestone done, so every page has
  something to show from the first click.

  The seeds create Sam, and "Try the demo" creates Sam again if the profile
  was deleted. Skills missing from the graph are skipped, and Sam is still
  created without a path when the graph has nothing to plan from.
  """

  alias Waypoint.{Gaps, Paths, Profiles, Repo, Taxonomy}

  @name "Sam (demo)"

  @profile %{
    name: @name,
    years_experience: 6,
    goal_kind: :stack,
    goal: "Backend developer on an Elixir and Phoenix team",
    goal_details:
      "Moving from PHP and Laravel to Elixir. Has about 20 minutes before standup each day.",
    daily_minutes: 20
  }

  @skills [
    {"PHP", :expert, 6},
    {"Laravel", :advanced, 5},
    {"MySQL", :advanced, 6},
    {"REST API", :advanced, 5},
    {"Git", :advanced, 6},
    {"JavaScript", :working, 4},
    {"Vue.js", :working, 2},
    {"Docker", :working, 3},
    {"Redis", :beginner, 1}
  ]

  @days_into_path 5

  @doc """
  Returns the demo profile, creating it the first time.

  Takes `today: date` so the path can be started relative to another day.
  """
  def ensure_profile(opts \\ []) do
    case Profiles.get_profile_by_name(@name) do
      nil -> create_profile(Keyword.get_lazy(opts, :today, &Date.utc_today/0))
      profile -> {:ok, profile}
    end
  end

  defp create_profile(today) do
    Repo.transact(fn ->
      with {:ok, sam} <- Profiles.create_profile(@profile),
           :ok <- add_skills(sam),
           {:ok, _targets} <- Gaps.suggest_targets(sam),
           {:ok, _step} <- start_path(sam.id, Date.add(today, -@days_into_path)) do
        {:ok, Profiles.get_profile!(sam.id)}
      end
    end)
  end

  defp add_skills(sam) do
    Enum.reduce_while(@skills, :ok, fn {name, level, years}, :ok ->
      with %{id: skill_id} <- Taxonomy.get_skill_by_name(name),
           {:ok, _} <- Profiles.add_skill(sam, %{skill_id: skill_id, level: level, years: years}) do
        {:cont, :ok}
      else
        nil -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp start_path(profile_id, started_on) do
    sam = Profiles.get_profile!(profile_id)

    case Paths.build_path(sam, today: started_on) do
      {:ok, %{steps: [first | _]}} ->
        Paths.complete_step(sam, first, now: DateTime.new!(Date.add(started_on, 1), ~T[08:40:00]))

      {:error, :no_gaps} ->
        {:ok, nil}
    end
  end
end
