defmodule KjogviWeb.ErrorHTMLTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  defp heading(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("main #error-page h1")
    |> LazyHTML.text()
    |> String.trim()
  end

  test "an unknown URL gets the error page", %{conn: conn} do
    html = conn |> get("/no/such/page") |> html_response(404)

    assert heading(html) == "Not Found"
  end

  test "an exception raised by a page gets the error page", %{conn: conn} do
    {404, _headers, html} =
      assert_error_sent :not_found, fn -> get(conn, "/species/Parus_minor") end

    assert heading(html) == "Not Found"
  end

  test "an admin page gets the error page for a guest", %{conn: conn} do
    html = conn |> get("/admin/users") |> html_response(404)

    assert heading(html) == "Not Found"
  end

  test "renders any other error status" do
    for {status, title} <- [{"500", "Internal Server Error"}, {"400", "Bad Request"}] do
      assert KjogviWeb.ErrorHTML |> render_to_string(status, "html", []) |> heading() == title
    end
  end
end
