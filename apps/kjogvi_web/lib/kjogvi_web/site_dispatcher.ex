defmodule KjogviWeb.SiteDispatcher do
  @moduledoc """
  Picks the router for a request: `KjogviWeb.StandaloneRouter` when the reverse
  proxy marked it as belonging to a user's standalone site (see
  `Kjogvi.Accounts.StandaloneSite`), `KjogviWeb.Router` otherwise.

  The mark is the site's token in the `x-standalone-token` header. A request with
  an unrecognized token is refused rather than passed to the main router, so a
  misconfigured or revoked site never turns into the communal one.
  """

  @behaviour Plug

  import Plug.Conn

  alias Kjogvi.Accounts.StandaloneSite

  @header "x-standalone-token"

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case get_req_header(conn, @header) do
      [] -> dispatch(conn, KjogviWeb.Router)
      [token] -> dispatch_standalone(conn, StandaloneSite.get_user(token))
      _ambiguous -> refuse(conn)
    end
  end

  @doc """
  Name of the header carrying the token.
  """
  def header, do: @header

  @doc """
  Whether the request is for a standalone site, valid or not. Relies on the header
  alone, so it also answers for requests that failed before being dispatched.
  """
  def standalone?(conn), do: get_req_header(conn, @header) != []

  defp dispatch_standalone(conn, nil), do: refuse(conn)

  defp dispatch_standalone(conn, user) do
    conn
    |> put_private(:standalone_user, user)
    |> dispatch(KjogviWeb.StandaloneRouter)
  end

  defp dispatch(conn, router), do: router.call(conn, router.init([]))

  defp refuse(conn) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(:not_found, "Not Found")
    |> halt()
  end
end
