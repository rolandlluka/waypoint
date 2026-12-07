defmodule Waypoint.Paths.Exercises do
  @moduledoc """
  Built-in exercises for study sessions, written per level so they work for
  any skill in the graph and need no network.

  Each level has a short rotation of exercises that fit the level's meaning,
  from reading about a skill at `:aware` to teaching it at `:expert`. A
  milestone's sessions walk through the rotation in order and start over
  when it runs out.
  """

  @type exercise :: %{title: String.t(), task: String.t(), done_when: String.t()}

  @exercises %{
    aware: [
      {"Find out what {skill} is for",
       "Read the official introduction to {skill}. Write down the problem it solves and one project where you would reach for it.",
       "You can explain in two sentences what {skill} is for."},
      {"See {skill} in action",
       "Read or watch one short getting-started example of {skill} from start to finish, without typing along.",
       "You can name the main steps the example went through."},
      {"Place {skill} on your map",
       "Compare {skill} with a tool you already use for a similar job. Note one thing it does better and one it does worse.",
       "You have one strength and one weakness written down."}
    ],
    beginner: [
      {"Run your first {skill} example",
       "Install {skill} or open an online playground, and run the smallest example from the official docs.",
       "The example runs and gives the result the docs describe."},
      {"Change a working example",
       "Take a {skill} example that works and change one thing: a value, a name or a step. Predict the result before you run it.",
       "Your prediction matched, or you know why it didn't."},
      {"Follow the tutorial",
       "Work through the next section of an official {skill} tutorial, typing every line yourself.",
       "Your copy works and you can say what each part does."},
      {"Break it on purpose",
       "Put one mistake into a working {skill} example and read the error it gives.",
       "You can explain the error message in your own words."}
    ],
    working: [
      {"Build a small feature",
       "Pick a feature you could ship at work and build its smallest useful part with {skill}, without a tutorial.",
       "That part works end to end, even if it is rough."},
      {"Write a test",
       "Add a test for something you built with {skill}, using the testing tools its community uses.",
       "The test passes, and fails when you break the code."},
      {"Trace real code",
       "Open a well-known open-source project that uses {skill} and follow one feature from where it starts to its result.",
       "You can sketch the path the code takes."},
      {"Fix a rough edge",
       "Find a bug, warning or awkward spot in your {skill} code and fix it properly.",
       "The fix is in and you know why it was needed."}
    ],
    advanced: [
      {"Review like a senior",
       "Review a piece of {skill} code, yours or open source, and write down three concrete improvements.",
       "You have three changes, each with a reason."},
      {"Compare two designs",
       "Sketch two ways to structure a feature with {skill} and write down the trade-offs.",
       "You can say which one you would pick and why."},
      {"Look under the hood",
       "Read how one {skill} feature you use often works inside, in its docs or source.",
       "You can explain it to a colleague without notes."},
      {"Measure it",
       "Benchmark or profile something you built with {skill} and change one thing to make it faster or simpler.",
       "You have a before and after to compare."}
    ],
    expert: [
      {"Teach it",
       "Write a short explainer on a tricky part of {skill} for a teammate who is new to it.",
       "A newcomer could follow it without asking you."},
      {"Contribute", "Pick an open issue in a {skill} library or its docs and work toward a fix.",
       "You have a draft change or a written analysis."},
      {"Find the edge",
       "Find a case where {skill} behaves in a surprising way and write the smallest example that shows it.",
       "The example shows the behaviour in a few lines."}
    ]
  }

  @doc "The exercise for session `number` (from 1) of bringing `skill_name` to `level`."
  @spec pick(String.t(), atom(), pos_integer()) :: exercise()
  def pick(skill_name, level, number) when number >= 1 do
    exercises = Map.fetch!(@exercises, level)
    {title, task, done_when} = Enum.at(exercises, rem(number - 1, length(exercises)))

    %{
      title: fill(title, skill_name),
      task: fill(task, skill_name),
      done_when: fill(done_when, skill_name)
    }
  end

  defp fill(text, skill_name), do: String.replace(text, "{skill}", skill_name)
end
