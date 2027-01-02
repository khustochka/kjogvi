defmodule KjogviWeb.StandaloneScope do
  @moduledoc """
  Sets the scope of standalone site requests: the `:user` area of the site's
  owner, marked `standalone`. There is no `current_user`, as standalone sites
  have no login.

  Requests get the owner from `KjogviWeb.SiteDispatcher`. LiveView sockets bypass
  it, so the owner's ID travels in the signed live session instead.
  """

  import Plug.Conn

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.User
  alias Kjogvi.Scope

  @doc """
  Plug assigning the scope.
  """
  def put_standalone_scope(%{private: %{standalone_user: user}} = conn, _opts) do
    assign(conn, :current_scope, scope(user))
  end

  @doc """
  Session for the standalone `live_session`.
  """
  def live_session(%{private: %{standalone_user: user}}) do
    %{"standalone_user_id" => user.id}
  end

  @doc """
  Mirrors `put_standalone_scope/2` for LiveViews. The user is reloaded on connect,
  so a page left open does not outlive a revoked site.
  """
  def on_mount(:default, _params, %{"standalone_user_id" => user_id}, socket) do
    socket =
      Phoenix.Component.assign_new(socket, :current_scope, fn ->
        user_id |> Accounts.get_user!() |> scope()
      end)

    case socket.assigns.current_scope.subject_user do
      %User{standalone_token: nil} -> {:halt, Phoenix.LiveView.redirect(socket, to: "/")}
      %User{} -> {:cont, socket}
    end
  end

  defp scope(user), do: %Scope{area: :user, subject_user: user, standalone: true}
end
