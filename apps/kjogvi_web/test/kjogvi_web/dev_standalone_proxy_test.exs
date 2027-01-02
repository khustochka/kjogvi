defmodule KjogviWeb.DevStandaloneProxyTest do
  use KjogviWeb.ConnCase, async: true

  import Kjogvi.AccountsFixtures

  alias Kjogvi.Accounts.StandaloneSite
  alias KjogviWeb.DevStandaloneProxy

  defp request(host) do
    %{build_conn(:get, "/") | host: host}
    |> DevStandaloneProxy.call([])
    |> KjogviWeb.Endpoint.call([])
  end

  test "a user's subdomain serves their standalone site" do
    {:ok, user} = StandaloneSite.generate_token(user_fixture())

    conn = request("#{user.nickname}.localhost")

    assert html_response(conn, 200)
    assert %{standalone: true, subject_user: %{id: id}} = conn.assigns.current_scope
    assert id == user.id
  end

  test "a subdomain without a site is refused" do
    user = user_fixture()

    assert "#{user.nickname}.localhost" |> request() |> response(404)
    assert "nobody.localhost" |> request() |> response(404)
  end

  test "other hosts serve the main site" do
    conn = request("localhost")

    assert html_response(conn, 200)
    refute conn.assigns.current_scope.standalone
  end

  test "url/2 keeps the scheme and port of the current server" do
    user = user_fixture(nickname: "birder")

    assert DevStandaloneProxy.url(user, URI.parse("http://localhost:4000/admin/users")) ==
             "http://birder.localhost:4000/"
  end
end
