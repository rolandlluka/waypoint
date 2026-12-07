defmodule Waypoint.LLM.BreakerTest do
  use ExUnit.Case, async: true

  alias Waypoint.LLM.Breaker

  defp start_breaker(opts) do
    name = :"breaker_#{System.unique_integer([:positive])}"
    start_supervised!({Breaker, Keyword.put(opts, :name, name)})
    name
  end

  defp fail(breaker, reason \\ :timeout) do
    Breaker.record(breaker, {:error, reason})
    _ = :sys.get_state(breaker)
  end

  test "opens after the threshold of failures in a row" do
    breaker = start_breaker(threshold: 2, cool_off: :timer.minutes(1))

    fail(breaker)
    assert Breaker.allow?(breaker)

    fail(breaker)
    refute Breaker.allow?(breaker)
  end

  test "a success resets the count" do
    breaker = start_breaker(threshold: 2, cool_off: :timer.minutes(1))

    fail(breaker)
    Breaker.record(breaker, {:ok, %{}})
    fail(breaker)

    assert Breaker.allow?(breaker)
  end

  test "lets a call through after the cool-off and closes on success" do
    breaker = start_breaker(threshold: 1, cool_off: 0)

    fail(breaker)
    assert Breaker.allow?(breaker)

    Breaker.record(breaker, {:ok, %{}})
    assert %{failures: 0, open_until: nil} = :sys.get_state(breaker)
  end

  test "a missing API key does not count as a failure" do
    breaker = start_breaker(threshold: 1, cool_off: :timer.minutes(1))

    fail(breaker, :not_configured)

    assert Breaker.allow?(breaker)
  end
end
