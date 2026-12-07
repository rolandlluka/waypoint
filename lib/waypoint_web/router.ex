defmodule WaypointWeb.Router do
  use WaypointWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {WaypointWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", WaypointWeb do
    pipe_through :browser

    live "/", HomeLive, :index
    get "/demo", DemoController, :show

    live "/profiles", ProfileLive.Index, :index
    live "/profiles/new", ProfileLive.Form, :new
    live "/profiles/:id", ProfileLive.Show, :show
    live "/profiles/:id/edit", ProfileLive.Form, :edit
    live "/profiles/:id/gaps", ProfileLive.Gaps, :index
    live "/profiles/:id/path", ProfileLive.Path, :index
    live "/profiles/:id/today", ProfileLive.Today, :index

    live "/skills", SkillLive.Index, :index
  end

  # Other scopes may use custom stacks.
  # scope "/api", WaypointWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard in development
  if Application.compile_env(:waypoint, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: WaypointWeb.Telemetry
    end
  end
end
