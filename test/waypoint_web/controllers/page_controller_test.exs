defmodule WaypointWeb.PageControllerTest do
  use WaypointWeb.ConnCase, async: true

  test "GET / goes to the profiles", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert redirected_to(conn) == ~p"/profiles"
  end
end
