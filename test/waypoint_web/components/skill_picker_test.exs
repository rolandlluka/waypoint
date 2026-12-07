defmodule WaypointWeb.SkillPickerTest do
  use ExUnit.Case, async: true

  alias WaypointWeb.SkillPicker

  defp entry(id, name, path) do
    %{id: id, skill: %{name: name, slug: String.downcase(name)}, depth: length(path), path: path}
  end

  defp picker(query) do
    %SkillPicker{
      query: query,
      choices: [
        entry(1, "JavaScript", []),
        entry(2, "React.js", ["JavaScript"]),
        entry(3, "Java", []),
        entry(4, "PHP", []),
        entry(5, "Laravel", ["PHP"]),
        entry(6, "Golang", [])
      ]
    }
  end

  defp names(picker), do: picker |> SkillPicker.matches() |> Enum.map(& &1.skill.name)

  describe "matches/1" do
    test "lists every choice in outline order for an empty search" do
      assert names(picker("  ")) == ["JavaScript", "React.js", "Java", "PHP", "Laravel", "Golang"]
    end

    test "ranks the exact name, then leading matches, then skills under a matching parent" do
      assert names(picker("Java")) == ["Java", "JavaScript", "React.js"]
      assert names(picker("php")) == ["PHP", "Laravel"]
    end

    test "puts the shorter name first among equal matches" do
      assert names(picker("ja")) == ["Java", "JavaScript", "React.js"]
    end

    test "finds a search inside a name" do
      assert names(picker("lang")) == ["Golang"]
      assert names(picker("cobol")) == []
    end
  end

  test "pick/2 fills the field with the skill's name and closes the list" do
    picked = "lar" |> picker() |> Map.put(:open?, true) |> SkillPicker.pick("5")

    assert picked.picked.id == 5
    assert picked.query == "Laravel"
    refute picked.open?
    assert SkillPicker.pick(picker("x"), "99").picked == nil
  end

  test "search/2 lets go of the picked skill and opens the list" do
    searched = "lar" |> picker() |> SkillPicker.pick(5) |> SkillPicker.search("lara")

    assert searched.picked == nil
    assert searched.open?
  end

  test "put_skill_id/2 fills a blank skill_id only from an exact name" do
    assert SkillPicker.put_skill_id(%{"skill_id" => ""}, picker(" php ")) == %{"skill_id" => "4"}
    assert SkillPicker.put_skill_id(%{"skill_id" => "5"}, picker("php")) == %{"skill_id" => "5"}
    assert SkillPicker.put_skill_id(%{"skill_id" => ""}, picker("ph")) == %{"skill_id" => ""}
  end
end
