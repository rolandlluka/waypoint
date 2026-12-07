defmodule Waypoint.LLM.Breaker do
  @moduledoc """
  A circuit breaker for LLM calls.

  After `:threshold` failures in a row the breaker opens and `allow?/1`
  returns false for `:cool_off` milliseconds, so the app falls back to rules
  at once instead of waiting on an API that is down. The first call after the
  cool-off is let through; a success closes the breaker, a failure opens it
  again. A missing API key is not counted, since retrying cannot fix it.
  """

  use GenServer

  @doc "Options: `:name`, `:threshold` (default 3) and `:cool_off` in ms (default 60s)."
  def start_link(opts) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc "Whether a call may go out now."
  @spec allow?(GenServer.server()) :: boolean()
  def allow?(server \\ __MODULE__), do: GenServer.call(server, :allow?)

  @doc "Records the result of a call."
  @spec record(GenServer.server(), {:ok, term()} | {:error, term()}) :: :ok
  def record(server \\ __MODULE__, result), do: GenServer.cast(server, {:record, result})

  @impl true
  def init(opts) do
    {:ok,
     %{
       threshold: Keyword.get(opts, :threshold, 3),
       cool_off: Keyword.get(opts, :cool_off, :timer.seconds(60)),
       failures: 0,
       open_until: nil
     }}
  end

  @impl true
  def handle_call(:allow?, _from, %{open_until: nil} = state), do: {:reply, true, state}

  def handle_call(:allow?, _from, state) do
    {:reply, now() >= state.open_until, state}
  end

  @impl true
  def handle_cast({:record, {:ok, _reply}}, state) do
    {:noreply, %{state | failures: 0, open_until: nil}}
  end

  def handle_cast({:record, {:error, :not_configured}}, state), do: {:noreply, state}

  def handle_cast({:record, {:error, _reason}}, state) do
    failures = state.failures + 1

    open_until =
      if failures >= state.threshold, do: now() + state.cool_off, else: state.open_until

    {:noreply, %{state | failures: failures, open_until: open_until}}
  end

  defp now, do: System.monotonic_time(:millisecond)
end
