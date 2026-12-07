defmodule Waypoint.ClaudeStubs do
  @moduledoc """
  Stubs the Claude Messages API in tests through `Req.Test`, so the real
  HTTP client, the deadline and the fallbacks all run without the network.
  """

  import Plug.Conn

  @doc "Claude answers with this JSON object."
  def stub_claude_json(json) do
    stub_claude(fn conn -> Req.Test.json(conn, message(Jason.encode!(json))) end)
  end

  @doc "The API answers with an error status."
  def stub_claude_status(status) do
    stub_claude(&send_resp(&1, status, ~s({"type":"error"})))
  end

  @doc "Stubs the API with any plug function."
  def stub_claude(plug), do: Req.Test.stub(Waypoint.LLM.Anthropic, plug)

  @doc "A Messages API reply whose text block holds `text`."
  def message(text, stop_reason \\ "end_turn") do
    %{
      "type" => "message",
      "role" => "assistant",
      "stop_reason" => stop_reason,
      "content" => [
        %{"type" => "thinking", "thinking" => ""},
        %{"type" => "text", "text" => text}
      ]
    }
  end
end
