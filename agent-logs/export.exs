defmodule SessionExport do
  @moduledoc """
  Exports a Claude Code session log as a readable, sanitized JSONL file.

  Claude Code keeps every session as JSONL under `~/.claude/projects/`. Besides
  the conversation it records raw API requests, account and organization
  identifiers, the local environment and telemetry. This keeps only what a
  reviewer needs to follow the work: each user and assistant message with its
  text, tool calls and tool results, in order, with a timestamp.

  Then it redacts what must not be published. Paths inside this repository
  become relative to it, so `/Users/me/code/waypoint/lib/x.ex` reads
  `lib/x.ex`, and every other path under the home folder becomes
  `<local-path>`. Temp paths, Claude's per-project folder names (which name
  other local projects), emails, UUIDs, API keys, the local username
  (`$USER`) and any words listed one per line in an optional words file,
  such as an email domain or the name of another project mentioned in a
  command, are replaced too. Images become a placeholder, and injected
  `<system-reminder>` blocks and model thinking are left out.

  Usage:

      elixir agent-logs/export.exs SESSION.jsonl OUTPUT.jsonl [WORDS_FILE]
  """

  @reminders {~r/<system-reminder>.*?<\/system-reminder>\s*/s, ""}

  @redactions [
    {~r{(?:/private)?/tmp/claude-\d+}, "<tmp>"},
    {~r/\bclaude-\d{3,}\b/, "claude-<uid>"},
    {~r/-Users-[A-Za-z0-9._-]+/, "<claude-project-dir>"},
    {~r/scratch-workspaces\/\S+/, "scratch-workspaces/<id>"},
    {~r/\b[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}\b/,
     "<email>"},
    {~r/(?<![0-9a-f])[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?![0-9a-f])/i,
     "<id>"},
    {~r/sk-ant-[A-Za-z0-9_-]{8,}/, "sk-ant-<redacted>"}
  ]

  def run([source, target | words_file]) when length(words_file) <= 1 do
    words = [System.fetch_env!("USER") | Enum.flat_map(words_file, &read_words/1)]

    redactions =
      [@reminders | local_paths()] ++
        @redactions ++ Enum.map(words, &{literal_pattern(&1, "i"), "<redacted>"})

    lines =
      source
      |> File.stream!()
      |> Stream.flat_map(&decode/1)
      |> Stream.filter(&conversation?/1)
      |> Stream.map(&export(&1, redactions))
      |> Stream.reject(&(&1.content == []))
      |> Enum.map(&[JSON.encode!(&1), ?\n])

    File.write!(target, lines)
    IO.puts("Wrote #{length(lines)} messages to #{target}")
  end

  def run(_args) do
    IO.puts(
      :stderr,
      "Usage: elixir agent-logs/export.exs SESSION.jsonl OUTPUT.jsonl [WORDS_FILE]"
    )

    System.halt(1)
  end

  defp read_words(path) do
    path
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp local_paths do
    root = Path.expand("..", __DIR__)
    home_root = String.replace_prefix(root, System.user_home!(), "~")

    Enum.flat_map(
      [root, home_root],
      &[{literal_pattern(&1 <> "/"), ""}, {literal_pattern(&1), "."}]
    ) ++
      [
        {~r{/Users/[^\s"'`)\]]+}, "<local-path>"},
        {~r{(?<![\w.~])~/[^\s"'`)\]]+}, "<local-path>"}
      ]
  end

  defp literal_pattern(text, opts \\ ""), do: Regex.compile!(Regex.escape(text), opts)

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, record} -> [record]
      {:error, _partial_line} -> []
    end
  end

  defp conversation?(%{"type" => type, "message" => %{}} = record)
       when type in ["user", "assistant"],
       do: not Map.get(record, "isMeta", false)

  defp conversation?(_record), do: false

  defp export(record, redactions) do
    %{
      type: record["type"],
      timestamp: record["timestamp"],
      content: record["message"]["content"] |> blocks() |> Enum.flat_map(&block(&1, redactions))
    }
  end

  defp blocks(text) when is_binary(text), do: [%{"type" => "text", "text" => text}]
  defp blocks(blocks) when is_list(blocks), do: blocks
  defp blocks(_other), do: []

  defp block(%{"type" => "text", "text" => text}, redactions) do
    case redact(text, redactions) |> String.trim() do
      "" -> []
      text -> [%{type: "text", text: text}]
    end
  end

  defp block(%{"type" => "tool_use", "name" => name, "input" => input}, redactions) do
    [%{type: "tool_use", name: name, input: redact(input, redactions)}]
  end

  defp block(%{"type" => "tool_result"} = result, redactions) do
    output =
      result
      |> Map.get("content")
      |> blocks()
      |> Enum.map_join("\n", &result_text/1)
      |> redact(redactions)

    [%{type: "tool_result", output: output, is_error: Map.get(result, "is_error", false)}]
  end

  defp block(%{"type" => "image"}, _redactions), do: [%{type: "text", text: "[image]"}]
  defp block(_thinking_or_other, _redactions), do: []

  defp result_text(%{"type" => "text", "text" => text}), do: text
  defp result_text(%{"type" => "image"}), do: "[image]"
  defp result_text(_other), do: ""

  defp redact(text, redactions) when is_binary(text) do
    Enum.reduce(redactions, text, fn {pattern, replacement}, acc ->
      Regex.replace(pattern, acc, replacement)
    end)
  end

  defp redact(map, redactions) when is_map(map),
    do: Map.new(map, fn {key, value} -> {key, redact(value, redactions)} end)

  defp redact(list, redactions) when is_list(list), do: Enum.map(list, &redact(&1, redactions))
  defp redact(other, _redactions), do: other
end

SessionExport.run(System.argv())
