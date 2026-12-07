defmodule Waypoint.LLM do
  @moduledoc """
  Asks Claude for JSON that matches a schema.

  Each call runs in a supervised task with a hard deadline and goes through
  `Waypoint.LLM.Breaker`, so a slow or failing API costs one timeout at most
  and is then skipped for a while. Callers always get `{:error, reason}`
  rather than an exception, and are expected to fall back to rules.
  """

  require Logger

  alias Waypoint.LLM.{Anthropic, Breaker}

  @type request :: %{
          system: String.t(),
          prompt: String.t(),
          schema: map(),
          max_tokens: pos_integer()
        }

  @type error ::
          :not_configured
          | :circuit_open
          | :timeout
          | :crashed
          | :refused
          | :truncated
          | :invalid_reply
          | {:http_status, pos_integer()}
          | {:transport, term()}

  @doc """
  Sends the request and returns the decoded JSON object.

  Options: `:timeout` overrides the configured deadline in milliseconds,
  `:breaker` names the breaker to use, and the rest go to the client.
  """
  @spec request_json(request(), keyword()) :: {:ok, map()} | {:error, error()}
  def request_json(request, opts \\ []) do
    {breaker, opts} = Keyword.pop(opts, :breaker, Breaker)
    {timeout, opts} = Keyword.pop_lazy(opts, :timeout, fn -> config(:timeout) end)

    if Breaker.allow?(breaker) do
      result = run(request, timeout, opts)
      Breaker.record(breaker, result)
      log(result)
      result
    else
      {:error, :circuit_open}
    end
  end

  @doc "A short, user-facing explanation of why a call failed."
  @spec describe_error(error() | atom()) :: String.t()
  def describe_error(:not_configured), do: "no API key is set"
  def describe_error(:circuit_open), do: "it failed several times in a row, so it is paused"
  def describe_error(:timeout), do: "it took too long to answer"
  def describe_error(:refused), do: "it declined the request"
  def describe_error(:truncated), do: "its answer was cut off"
  def describe_error(:invalid_reply), do: "its answer was not in the expected format"
  def describe_error(:no_valid_targets), do: "it picked no skills from the skill graph"
  def describe_error({:http_status, 401}), do: "the API key was rejected"
  def describe_error({:http_status, 429}), do: "it is rate limited"
  def describe_error({:http_status, status}) when status >= 500, do: "the service is down"
  def describe_error({:http_status, status}), do: "the request failed with status #{status}"
  def describe_error({:transport, _reason}), do: "it could not be reached"
  def describe_error(_reason), do: "something went wrong"

  defp run(request, timeout, opts) do
    task =
      Task.Supervisor.async_nolink(Waypoint.TaskSupervisor, Anthropic, :request_json, [
        request,
        opts
      ])

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, _reason} -> {:error, :crashed}
      nil -> {:error, :timeout}
    end
  end

  defp log({:ok, _reply}), do: :ok
  defp log({:error, reason}), do: Logger.warning("LLM request failed: #{inspect(reason)}")

  defp config(key), do: Application.fetch_env!(:waypoint, __MODULE__) |> Keyword.fetch!(key)
end
