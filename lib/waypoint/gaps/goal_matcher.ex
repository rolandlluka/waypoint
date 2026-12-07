defmodule Waypoint.Gaps.GoalMatcher do
  @moduledoc """
  Finds the skills a goal needs using only the skill graph.

  Skills named in the goal become targets together with their ancestors,
  which they build on. For a new stack the whole subtree below a named skill
  is included too, so "Elixir" brings in OTP, Ecto and Phoenix. Common role
  words such as "backend" add the skills that role usually needs.

  Skills named in the details count too, with their ancestors, except where
  the developer says they are leaving them: a skill after "moving from",
  "instead of", "coming from" and similar phrases is skipped up to the next
  "to", "into", "but" or the end of the sentence, so "Moving from PHP to
  Elixir" targets Elixir only.

  This rule-based matcher needs no network, so it is also what Waypoint falls
  back to when an LLM is unavailable.
  """

  alias Waypoint.Profiles.ProfileSkill
  alias Waypoint.Taxonomy.{Skill, Tree}

  @aliases %{
    "react" => ["React.js"],
    "vue" => ["Vue.js"],
    "node" => ["Node.js"],
    "nodejs" => ["Node.js"],
    "postgres" => ["PostgreSQL"],
    "k8s" => ["Kubernetes"],
    "rails" => ["Ruby on Rails"],
    "liveview" => ["Phoenix LiveView"],
    "gcp" => ["Google Cloud"]
  }

  @leaving ~r/(?:\b(?:mov(?:e|ed|ing)|migrat(?:e|ed|ing)|switch(?:ed|ing)?|transition(?:ed|ing)?|com(?:e|ing)|came)\s+(?:away\s+)?from|\baway\s+from|\bleaving|\binstead\s+of|\brather\s+than|\breplacing|\bused\s+to|\bbackground\s+in)\b.*?(?=\b(?:to|into|towards?|but)\b|[.;:!?\n]|$)/

  @backend ["REST API", "SQL", "Docker", "Git"]
  @frontend ["HTML", "CSS", "JavaScript"]

  @roles %{
    "backend" => @backend,
    "back-end" => @backend,
    "back end" => @backend,
    "frontend" => @frontend,
    "front-end" => @frontend,
    "front end" => @frontend,
    "full stack" => @backend ++ @frontend,
    "full-stack" => @backend ++ @frontend,
    "fullstack" => @backend ++ @frontend,
    "data engineer" => ["Data Engineering", "SQL", "Python"],
    "ml engineer" => ["Machine Learning", "Python"]
  }

  @type target :: %{skill: map(), level: atom()}

  @doc """
  The skills a goal and its details need, each with the level to reach.

  Named skills, their ancestors, role skills and direct children of a new
  stack aim for `:working`; deeper parts of a new stack aim for `:beginner`.
  """
  @spec targets(atom(), String.t(), String.t() | nil, Tree.t()) :: [target()]
  def targets(goal_kind, goal, details, %Tree{} = tree) do
    phrases = phrases(tree)
    {named, roles} = goal |> Skill.slugify() |> matches(phrases)
    {in_details, _roles} = details |> wanted_text() |> matches(phrases)

    [
      Enum.map(named ++ in_details, &{&1, :working}),
      for(
        skill <- named ++ in_details,
        ancestor <- Tree.ancestors(tree, skill.id),
        do: {ancestor, :working}
      ),
      for(
        skill <- named,
        goal_kind == :stack,
        {child, distance} <- Tree.descendants(tree, skill.id),
        do: {child, if(distance == 1, do: :working, else: :beginner)}
      ),
      Enum.map(roles, &{&1, :working})
    ]
    |> Enum.concat()
    |> Enum.group_by(fn {skill, _level} -> skill.id end)
    |> Enum.map(fn {_id, [{skill, _} | _] = found} ->
      %{skill: skill, level: found |> Enum.map(&elem(&1, 1)) |> Enum.max_by(&ProfileSkill.rank/1)}
    end)
    |> Enum.sort_by(&String.downcase(&1.skill.name))
  end

  defp wanted_text(nil), do: ""

  defp wanted_text(details) do
    @leaving
    |> Regex.replace(String.downcase(details), " ")
    |> Skill.slugify()
  end

  defp phrases(tree) do
    by_slug = tree |> Tree.nodes() |> Map.new(&{Skill.slugify(&1.name), &1})
    resolve = fn names -> for name <- names, skill = by_slug[Skill.slugify(name)], do: skill end

    Enum.concat([
      for({slug, skill} <- by_slug, do: {slug, :named, [skill]}),
      for({phrase, names} <- @aliases, do: {phrase, :named, resolve.(names)}),
      for({phrase, names} <- @roles, do: {phrase, :role, resolve.(names)})
    ])
    |> Enum.reject(fn {_phrase, _kind, skills} -> skills == [] end)
  end

  defp matches(text, phrases) do
    phrases
    |> Enum.flat_map(fn {phrase, _kind, _skills} = entry ->
      pattern = ~r/(?<![a-z0-9])#{Regex.escape(phrase)}(?![a-z0-9])/

      for [{start, length}] <- Regex.scan(pattern, text, return: :index),
          do: {start, length, entry}
    end)
    |> Enum.sort_by(fn {start, length, _entry} -> {-length, start} end)
    |> Enum.reduce([], &keep_unless_overlapping/2)
    |> Enum.reduce({[], []}, fn
      {_, _, {_, :named, skills}}, {named, roles} -> {skills ++ named, roles}
      {_, _, {_, :role, skills}}, {named, roles} -> {named, skills ++ roles}
    end)
  end

  defp keep_unless_overlapping({start, length, _} = match, kept) do
    overlaps? =
      Enum.any?(kept, fn {kept_start, kept_length, _} ->
        start < kept_start + kept_length and kept_start < start + length
      end)

    if overlaps?, do: kept, else: [match | kept]
  end
end
