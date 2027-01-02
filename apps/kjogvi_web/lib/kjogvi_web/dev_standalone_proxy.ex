defmodule KjogviWeb.DevStandaloneProxy do
  @moduledoc """
  Stands in for the reverse proxy in development, so that standalone sites can be
  browsed locally: requests for `<nickname>.localhost` get that user's token in the
  header `KjogviWeb.SiteDispatcher` reads. Browsers resolve any `*.localhost`
  name to the local machine.

  The user still needs a token; without one the site is refused, as in production.
  Plugged into the endpoint only where `:dev_routes` is on.
  """

  @behaviour Plug

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.User

  @host_suffix ".localhost"

  @doc """
  URL of the user's standalone site on the server that `uri` points to.
  """
  def url(%User{nickname: nickname}, %URI{} = uri) do
    URI.to_string(%URI{
      scheme: uri.scheme,
      host: nickname <> @host_suffix,
      port: uri.port,
      path: "/"
    })
  end

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    if String.ends_with?(conn.host, @host_suffix) do
      nickname = String.replace_suffix(conn.host, @host_suffix, "")

      Plug.Conn.put_req_header(
        conn,
        KjogviWeb.SiteDispatcher.header(),
        token(Accounts.get_user_by_nickname(nickname))
      )
    else
      conn
    end
  end

  # An empty token is refused by the dispatcher.
  defp token(%User{standalone_token: token}) when is_binary(token), do: token
  defp token(_no_site), do: ""
end
