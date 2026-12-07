defmodule Waypoint.ProfilesFixtures do
  @moduledoc """
  Helpers for creating profiles in tests.
  """

  alias Waypoint.Profiles

  def valid_profile_attributes(attrs \\ %{}) do
    Enum.into(attrs, %{
      name: "Sam",
      years_experience: 6,
      goal_kind: :stack,
      goal: "Backend developer on an Elixir team",
      daily_minutes: 20
    })
  end

  def profile_fixture(attrs \\ %{}) do
    {:ok, profile} = attrs |> valid_profile_attributes() |> Profiles.create_profile()
    profile
  end

  def profile_skill_fixture(profile, skill, attrs \\ %{}) do
    {:ok, profile_skill} =
      Profiles.add_skill(profile, Enum.into(attrs, %{skill_id: skill.id, level: :working}))

    profile_skill
  end
end
