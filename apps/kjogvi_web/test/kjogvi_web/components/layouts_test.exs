defmodule KjogviWeb.LayoutsTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias Kjogvi.Accounts.User
  alias KjogviWeb.Layouts

  defp render_app(assigns) do
    assigns = Enum.into(assigns, %{flash: %{}})

    rendered_to_string(~H"""
    <Layouts.app {assigns}>
      <p id="content">Content</p>
    </Layouts.app>
    """)
    |> LazyHTML.from_fragment()
  end

  defp count(html, selector), do: html |> LazyHTML.query(selector) |> Enum.count()

  describe "app/1" do
    test "renders the content once, in the chrome matching the area" do
      user = %User{id: 1, nickname: "birder"}

      for {area, public_headers} <- [community: 1, user: 1, private: 0, admin: 0] do
        scope = %Kjogvi.Scope{area: area, current_user: user, subject_user: user}
        html = render_app(current_scope: scope)

        assert count(html, "main #content") == 1
        assert count(html, "header nav[aria-label=Main]") == public_headers
      end
    end

    test "container width defaults to max-w-5xl and can be overridden" do
      for area <- [:community, :private] do
        scope = %Kjogvi.Scope{area: area, current_user: %User{id: 1, nickname: "birder"}}

        assert count(render_app(current_scope: scope), "main > .max-w-5xl") == 1

        wide = render_app(current_scope: scope, container_class: "max-w-7xl")
        assert count(wide, "main > .max-w-7xl") == 1
        assert count(wide, "main > .max-w-5xl") == 0
      end
    end

    test "renders flash messages" do
      html = render_app(current_scope: %Kjogvi.Scope{}, flash: %{"info" => "Saved"})

      assert html |> LazyHTML.query("#flash-group-info") |> LazyHTML.text() =~ "Saved"
    end
  end

  describe "pages" do
    # A page that forgets `Layouts.app` silently loses its menus and flash.
    test "render the app layout exactly once", %{conn: conn} do
      admin = login_user(conn, Kjogvi.AccountsFixtures.admin_fixture())

      pages =
        for %{verb: :get, path: path, metadata: %{phoenix_live_view: _}} <-
              KjogviWeb.Router.__routes__(),
            not String.contains?(path, ":"),
            not String.starts_with?(path, ["/admin/oban", "/admin/dashboard"]),
            page_conn = if(String.starts_with?(path, "/account"), do: conn, else: admin),
            resp = get(page_conn, path),
            resp.status != 302 do
          html = resp |> html_response(200) |> LazyHTML.from_document()

          assert {path, count(html, "main"), count(html, "#flash-group")} == {path, 1, 1}
          path
        end

      assert "/community/lifelist" in pages
      assert "/my/checklists" in pages
      assert "/admin/taxonomy" in pages
      assert "/account/login" in pages
    end

    test "controller pages render the app layout exactly once", %{conn: conn} do
      insert(:species_page, name_sci: "Parus major")

      for path <- ["/", "/species/Parus_major"] do
        html = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
        assert {path, count(html, "main"), count(html, "#flash-group")} == {path, 1, 1}
      end
    end

    test "an unknown user gets a 404 page within the app layout", %{conn: conn} do
      html = conn |> get("/users/nobody") |> html_response(404) |> LazyHTML.from_document()

      assert html |> LazyHTML.query("main h1") |> LazyHTML.text() =~ "Not Found"
      assert count(html, "main") == 1
    end
  end
end
