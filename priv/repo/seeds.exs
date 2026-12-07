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

{:ok, sam} = Waypoint.Demo.ensure_profile()
IO.puts("Demo profile ready: #{sam.name}")
