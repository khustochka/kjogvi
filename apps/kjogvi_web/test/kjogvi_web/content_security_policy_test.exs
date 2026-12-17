defmodule KjogviWeb.ContentSecurityPolicyTest do
  use KjogviWeb.ConnCase, async: true

  defp script_nonce(conn) do
    [policy] = get_resp_header(conn, "content-security-policy")
    [_, nonce] = Regex.run(~r/script-src [^;]*'nonce-([^']+)'/, policy)
    nonce
  end

  test "browser responses carry a CSP whose nonce matches the inline script", %{conn: conn} do
    conn = get(conn, ~p"/")

    [policy] = get_resp_header(conn, "content-security-policy")
    assert policy =~ "default-src 'self'"
    assert policy =~ "object-src 'none'"

    script =
      conn
      |> html_response(200)
      |> LazyHTML.from_document()
      |> LazyHTML.query("script:not([src])")

    assert LazyHTML.attribute(script, "nonce") == [script_nonce(conn)]
  end

  test "each request gets a fresh nonce", %{conn: conn} do
    refute script_nonce(get(conn, ~p"/")) == script_nonce(get(build_conn(), ~p"/"))
  end
end
