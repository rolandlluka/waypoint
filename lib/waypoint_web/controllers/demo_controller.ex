defmodule WaypointWeb.DemoController do
  @moduledoc """
  "Try the demo": opens Sam's Today page, creating the demo profile first if
  it isn't there.
  """

  use WaypointWeb, :controller

  alias Waypoint.Demo

  def show(conn, _params) do
    {:ok, sam} = Demo.ensure_profile()
    redirect(conn, to: ~p"/profiles/#{sam}/today")
  end
end
