defmodule KjogviWeb.Paths.StandalonePath do
  @moduledoc """
  Paths on a standalone site, verified against `KjogviWeb.StandaloneRouter`.

  Used by the standalone layout. Pages go through the scope-aware helpers
  (`LifelistPath`, `UserPath`), which delegate here when the scope is standalone.
  """

  use Phoenix.VerifiedRoutes,
    endpoint: KjogviWeb.Endpoint,
    router: KjogviWeb.StandaloneRouter,
    statics: KjogviWeb.static_paths()

  def home, do: ~p"/"

  def photos(1), do: ~p"/photos"
  def photos(page), do: ~p"/photos/page/#{page}"

  def lifelist(nil = _year, nil = _location, query), do: ~p"/lifelist?#{query}"
  def lifelist(year, nil = _location, query), do: ~p"/lifelist/#{year}?#{query}"
  def lifelist(nil = _year, location, query), do: ~p"/lifelist/#{location}?#{query}"
  def lifelist(year, location, query), do: ~p"/lifelist/#{year}/#{location}?#{query}"
end
