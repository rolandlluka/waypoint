alias Waypoint.Taxonomy

{:ok, imported} = Taxonomy.import_graph(Application.app_dir(:waypoint, "priv/repo/skills.json"))
IO.puts("Imported #{imported} skills from the starter kit graph")

missing_from_graph = [
  {"Elixir", nil},
  {"OTP", "Elixir"},
  {"Ecto", "Elixir"},
  {"Phoenix", "Elixir"},
  {"Phoenix LiveView", "Phoenix"},
  {"Ruby", nil},
  {"Ruby on Rails", "Ruby"},
  {"Rust", nil},
  {"Clojure", nil},
  {"Scala", nil},
  {"Swift", nil}
]

for {name, parent_name} <- missing_from_graph, is_nil(Taxonomy.get_skill_by_name(name)) do
  parent_id = parent_name && Taxonomy.get_skill_by_name(parent_name).id
  {:ok, _skill} = Taxonomy.create_custom_skill(%{name: name, parent_id: parent_id})
end

IO.inspect(Taxonomy.count_by_source(), label: "Skills by source")

alias Waypoint.Profiles

if Enum.all?(Profiles.list_profiles(), &(&1.name != "Sam (demo)")) do
  {:ok, sam} =
    Profiles.create_profile(%{
      name: "Sam (demo)",
      years_experience: 6,
      goal_kind: :stack,
      goal: "Backend developer on an Elixir and Phoenix team",
      goal_details:
        "Moving from PHP and Laravel to Elixir. Has about 20 minutes before standup each day.",
      daily_minutes: 20
    })

  for {name, level, years} <- [
        {"PHP", :expert, 6},
        {"Laravel", :advanced, 5},
        {"MySQL", :advanced, 6},
        {"REST API", :advanced, 5},
        {"Git", :advanced, 6},
        {"JavaScript", :working, 4},
        {"Vue.js", :working, 2},
        {"Docker", :working, 3},
        {"Redis", :beginner, 1}
      ] do
    skill = Taxonomy.get_skill_by_name(name)
    {:ok, _} = Profiles.add_skill(sam, %{skill_id: skill.id, level: level, years: years})
  end

  {:ok, _targets} = Waypoint.Gaps.suggest_targets(sam)

  started_on = Date.add(Date.utc_today(), -5)
  sam = Profiles.get_profile!(sam.id)
  {:ok, %{steps: [first | _]}} = Waypoint.Paths.build_path(sam, today: started_on)

  {:ok, _step} =
    Waypoint.Paths.complete_step(sam, first,
      now: DateTime.new!(Date.add(started_on, 1), ~T[08:40:00], "Etc/UTC")
    )

  IO.puts("Created the demo profile #{sam.name}, five days into a path with one step done")
end
