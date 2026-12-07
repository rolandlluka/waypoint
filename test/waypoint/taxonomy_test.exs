defmodule Waypoint.TaxonomyTest do
  use Waypoint.DataCase, async: true

  import Waypoint.TaxonomyFixtures

  alias Waypoint.Taxonomy
  alias Waypoint.Taxonomy.Skill

  describe "import_graph/1" do
    test "imports the starter kit graph with its ids and parents" do
      assert import_graph!() == 100

      jira = Taxonomy.get_skill_by_name("Jira")
      assert %Skill{id: 225, parent_id: 60, source: :graph} = jira
      assert %{graph: 100, custom: 0} = Taxonomy.count_by_source()
    end

    test "can run again without duplicating or losing skills" do
      import_graph!()
      import_graph!()

      assert %{graph: 100} = Taxonomy.count_by_source()
    end

    @tag :tmp_dir
    test "refuses a graph with a dangling parent", %{tmp_dir: dir} do
      path = Path.join(dir, "skills.json")

      File.write!(path, ~s([{"id": 1, "name": "SQL", "parent_id": null},
                             {"id": 2, "name": "Orphan", "parent_id": 99}]))

      assert {:error, {:unreachable, [2]}} = Taxonomy.import_graph(path)
      assert %{graph: 0} = Taxonomy.count_by_source()
    end

    @tag :tmp_dir
    test "refuses malformed entries", %{tmp_dir: dir} do
      path = Path.join(dir, "skills.json")
      File.write!(path, ~s([{"id": "1", "name": "SQL"}]))

      assert {:error, {:invalid_entry, _entry}} = Taxonomy.import_graph(path)
    end

    test "returns the file error for a missing file" do
      assert {:error, :enoent} = Taxonomy.import_graph("does/not/exist.json")
    end
  end

  describe "create_custom_skill/1" do
    setup do
      import_graph!()
      :ok
    end

    test "adds a skill under an existing parent" do
      phoenix_parent = custom_skill_fixture(%{name: "Elixir"})

      assert {:ok, skill} =
               Taxonomy.create_custom_skill(%{name: " Phoenix ", parent_id: phoenix_parent.id})

      assert %Skill{name: "Phoenix", slug: "phoenix", source: :custom} = skill
      assert skill.id > 1628
    end

    test "rejects a name that already exists, ignoring case" do
      assert {:error, changeset} = Taxonomy.create_custom_skill(%{name: "  node.JS "})
      assert "already exists in the skill graph" in errors_on(changeset).name
    end

    test "rejects a parent that does not exist" do
      assert {:error, changeset} = Taxonomy.create_custom_skill(%{name: "Elixir", parent_id: -1})
      assert "does not exist" in errors_on(changeset).parent_id
    end

    test "requires a name" do
      assert {:error, changeset} = Taxonomy.create_custom_skill(%{name: ""})
      assert "can't be blank" in errors_on(changeset).name
    end
  end

  describe "delete_custom_skill/1" do
    setup do
      import_graph!()
      :ok
    end

    test "removes a custom skill" do
      skill = custom_skill_fixture()

      assert {:ok, _skill} = Taxonomy.delete_custom_skill(skill)
      assert Taxonomy.get_skill_by_name(skill.name) == nil
    end

    test "keeps skills from the starter kit" do
      assert {:error, :graph_skill} =
               Taxonomy.delete_custom_skill(Taxonomy.get_skill_by_name("SQL"))
    end

    test "keeps a custom skill that still has children" do
      parent = custom_skill_fixture()
      custom_skill_fixture(%{parent_id: parent.id})

      assert {:error, :has_children} = Taxonomy.delete_custom_skill(parent)
    end
  end

  describe "outline/1" do
    setup do
      import_graph!()
      :ok
    end

    test "lists every skill" do
      assert length(Taxonomy.outline()) == 100
    end

    test "filters by name and keeps the ancestor path" do
      assert [%{skill: %Skill{name: "Next.js"}, path: ["JavaScript", "Node.js"]}] =
               Taxonomy.outline("next")
    end
  end
end
