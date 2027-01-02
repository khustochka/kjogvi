defmodule KjogviWeb.StandaloneRouter do
  @moduledoc """
  Routes of a user's standalone site: their public pages at top-level URLs.
  Anything not listed here does not exist on such a site.

  Requests arrive through `KjogviWeb.SiteDispatcher`.
  """

  use KjogviWeb, :router

  import KjogviWeb.Plug
  import KjogviWeb.StandaloneScope, only: [put_standalone_scope: 2]

  # The CSP is set by `KjogviWeb.ContentSecurityPolicy`, as in `KjogviWeb.Router`.
  # sobelow_skip ["Config.CSP"]
  pipeline :browser do
    plug :accepts, ["html"]
    plug :remove_trailing_slash
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {KjogviWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug KjogviWeb.ContentSecurityPolicy

    plug :put_standalone_scope
  end

  scope "/", KjogviWeb do
    pipe_through [:browser, :put_lifelist_status]

    live_session :standalone,
      session: {KjogviWeb.StandaloneScope, :live_session, []},
      on_mount: KjogviWeb.StandaloneScope do
      live "/", Live.Users.Show
      live "/lifelist", Live.Lifelist.Index, :index
      live "/lifelist/:year_or_location", Live.Lifelist.Index, :index
      live "/lifelist/:year/:location", Live.Lifelist.Index, :index
      live "/photos", Live.Photos.Index, :index
      live "/photos/page/:page", Live.Photos.Index, :index
    end

    get "/species/:slug", SpeciesController, :show
  end
end
