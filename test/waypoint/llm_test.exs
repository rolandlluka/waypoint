defmodule Waypoint.LLMTest do
  use ExUnit.Case, async: true

  import Waypoint.ClaudeStubs

  alias Waypoint.LLM
  alias Waypoint.LLM.Breaker

  @request %{
    system: "Answer in JSON.",
    prompt: "Name a colour.",
    schema: %{type: "object"},
    max_tokens: 1_000
  }

  @moduletag :capture_log

  setup do
    %{opts: [breaker: start_breaker(threshold: 10)]}
  end

  defp start_breaker(opts) do
    name = :"breaker_#{System.unique_integer([:positive])}"
    start_supervised!({Breaker, [name: name, cool_off: :timer.minutes(1)] ++ opts}, id: name)
    name
  end

  test "sends a structured output request and decodes the reply", %{opts: opts} do
    stub_claude(fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      body = Jason.decode!(body)

      assert Plug.Conn.get_req_header(conn, "x-api-key") == ["test-key"]
      assert Plug.Conn.get_req_header(conn, "anthropic-version") == ["2026-10-21"]
      assert body["model"] == "claude-opus-5-5"
      assert body["fallbacks"] == "default"
      assert body["output_config"]["format"]["type"] == "json_schema"

      Req.Test.json(conn, message(~s({"colour": "teal"})))
    end)

    assert LLM.request_json(@request, opts) == {:ok, %{"colour" => "teal"}}
  end

  test "reports a missing API key without calling the API", %{opts: opts} do
    stub_claude(fn _conn -> flunk("the API was called") end)

    assert LLM.request_json(@request, [api_key: nil] ++ opts) == {:error, :not_configured}
  end

  test "turns error statuses and transport errors into reasons", %{opts: opts} do
    stub_claude_status(529)
    assert LLM.request_json(@request, opts) == {:error, {:http_status, 529}}

    stub_claude(&Req.Test.transport_error(&1, :timeout))
    assert LLM.request_json(@request, opts) == {:error, :timeout}
  end

  test "rejects refusals, cut-off answers and text that is not JSON", %{opts: opts} do
    stub_claude(&Req.Test.json(&1, message("", "refusal")))
    assert LLM.request_json(@request, opts) == {:error, :refused}

    stub_claude(&Req.Test.json(&1, message(~s({"col), "max_tokens")))
    assert LLM.request_json(@request, opts) == {:error, :truncated}

    stub_claude(&Req.Test.json(&1, message("Teal, I think.")))
    assert LLM.request_json(@request, opts) == {:error, :invalid_reply}
  end

  test "gives up at the deadline", %{opts: opts} do
    stub_claude(fn conn ->
      Process.sleep(:infinity)
      conn
    end)

    assert LLM.request_json(@request, [timeout: 50] ++ opts) == {:error, :timeout}
  end

  test "stops calling the API once the breaker opens" do
    opts = [breaker: start_breaker(threshold: 2)]
    test = self()

    stub_claude(fn conn ->
      send(test, :called)
      Plug.Conn.send_resp(conn, 500, "")
    end)

    assert {:error, {:http_status, 500}} = LLM.request_json(@request, opts)
    assert {:error, {:http_status, 500}} = LLM.request_json(@request, opts)
    assert LLM.request_json(@request, opts) == {:error, :circuit_open}

    assert_received :called
    assert_received :called
    refute_received :called
  end
end
