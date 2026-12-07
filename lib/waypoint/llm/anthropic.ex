defmodule Waypoint.LLM.Anthropic do
  @moduledoc """
  Calls the Claude Messages API with Req and asks for structured JSON output.

  Elixir has no official Anthropic SDK, so this module builds the HTTP request
  itself. The API key comes from the `ANTHROPIC_API_KEY` environment variable
  through runtime config and only ever goes into a request header.

  Server-side fallbacks are on: if Claude declines on safety grounds, the API
  retries on another model inside the same call. Rate limits and overloads
  are retried once; anything else is returned as an error.
  """

  @url "https://api.anthropic.com/v1/messages"
  @api_version "2026-10-21"
  @fallback_beta "server-side-fallback-2026-07-01"
  @retry_statuses [429, 500, 502, 503, 504, 529]

  @doc "Sends the request and decodes the JSON text Claude replies with."
  @spec request_json(Waypoint.LLM.request(), keyword()) ::
          {:ok, map()} | {:error, Waypoint.LLM.error()}
  def request_json(request, opts \\ []) do
    with {:ok, api_key} <- api_key(opts),
         {:ok, reply} <- post(request, api_key),
         {:ok, text} <- reply_text(reply) do
      decode(text)
    end
  end

  @doc "The JSON body sent to the Messages API."
  @spec body(Waypoint.LLM.request()) :: map()
  def body(request) do
    %{
      model: config(:model),
      max_tokens: request.max_tokens,
      system: request.system,
      messages: [%{role: "user", content: request.prompt}],
      output_config: %{
        effort: config(:effort),
        format: %{type: "json_schema", schema: request.schema}
      },
      fallbacks: "default"
    }
  end

  defp post(request, api_key) do
    [
      url: @url,
      json: body(request),
      headers: [
        {"x-api-key", api_key},
        {"anthropic-version", @api_version},
        {"anthropic-beta", @fallback_beta}
      ],
      receive_timeout: config(:receive_timeout),
      retry: &retry?/2,
      max_retries: 1
    ]
    |> Keyword.merge(config(:req_options))
    |> Req.post()
    |> case do
      {:ok, %Req.Response{status: 200, body: reply}} -> {:ok, reply}
      {:ok, %Req.Response{status: status}} -> {:error, {:http_status, status}}
      {:error, %Req.TransportError{reason: :timeout}} -> {:error, :timeout}
      {:error, %Req.TransportError{reason: reason}} -> {:error, {:transport, reason}}
      {:error, exception} -> {:error, {:transport, exception.__struct__}}
    end
  end

  defp retry?(_request, %Req.Response{status: status}), do: status in @retry_statuses

  defp retry?(_request, %Req.TransportError{reason: reason}),
    do: reason in [:econnrefused, :closed]

  defp retry?(_request, _exception), do: false

  defp reply_text(%{"stop_reason" => "refusal"}), do: {:error, :refused}
  defp reply_text(%{"stop_reason" => "max_tokens"}), do: {:error, :truncated}

  defp reply_text(%{"content" => content}) when is_list(content) do
    case for(%{"type" => "text", "text" => text} <- content, do: text) do
      [] -> {:error, :invalid_reply}
      texts -> {:ok, Enum.join(texts)}
    end
  end

  defp reply_text(_reply), do: {:error, :invalid_reply}

  defp decode(text) do
    case Jason.decode(text) do
      {:ok, %{} = json} -> {:ok, json}
      _other -> {:error, :invalid_reply}
    end
  end

  defp api_key(opts) do
    case Keyword.get_lazy(opts, :api_key, fn -> config(:api_key) end) do
      key when is_binary(key) and key != "" -> {:ok, key}
      _missing -> {:error, :not_configured}
    end
  end

  defp config(key), do: :waypoint |> Application.fetch_env!(__MODULE__) |> Keyword.get(key)
end
