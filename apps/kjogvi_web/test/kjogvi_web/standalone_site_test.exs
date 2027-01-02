defmodule KjogviWeb.StandaloneSiteTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Kjogvi.AccountsFixtures

  alias Kjogvi.Accounts.StandaloneSite
  alias Kjogvi.Factory
  alias Kjogvi.ImagesFixtures

  setup %{conn: conn} do
    {:ok, user} = StandaloneSite.generate_token(user_fixture())

    %{conn: put_req_header(conn, "x-standalone-token", user.standalone_token), user: user}
  end

  defp observe(user, date) do
    {taxon, page} = Factory.create_species_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user, observ_date: date)
    )

    page
  end

  describe "pages" do
    test "the root is the owner's home page, linking to direct URLs", %{conn: conn, user: user} do
      observe(user, ~D[2023-05-10])
      observe(user_fixture(), ~D[2024-05-10])

      {:ok, lv, _html} = live(conn, "/")

      assert has_element?(lv, ~s|h2 a[href="/lifelist/2023"]|, "2023 Year List")
      refute has_element?(lv, "h2", "2024 Year List")
    end

    test "the lifelist shows only the owner's species", %{conn: conn, user: user} do
      own = observe(user, ~D[2023-05-10])
      other = observe(user_fixture(), ~D[2023-05-10])

      {:ok, lv, _html} = live(conn, "/lifelist")

      assert has_element?(lv, ~s|a[href="#{~p"/species/#{own}"}"]|)
      refute has_element?(lv, ~s|a[href="#{~p"/species/#{other}"}"]|)
    end

    test "lifelist filters patch to direct URLs", %{conn: conn, user: user} do
      observe(user, ~D[2022-05-10])
      observe(user, ~D[2023-05-10])

      {:ok, lv, _html} = live(conn, "/lifelist")

      render_patch(lv, "/lifelist/2023")

      assert has_element?(lv, "h1", "2023")
    end

    test "an empty filtered lifelist responds with 404", %{conn: conn} do
      assert conn |> get("/lifelist/2001") |> html_response(404)
    end

    test "photos are the owner's, paginated at direct URLs", %{conn: conn, user: user} do
      images = for _ <- 1..25, do: ImagesFixtures.image_fixture(user: user)
      other = ImagesFixtures.image_fixture(user: user_fixture())

      {:ok, lv, _html} = live(conn, "/photos")

      assert has_element?(lv, "#photos-#{List.last(images).id}")
      refute has_element?(lv, "#photos-#{other.id}")
      assert has_element?(lv, ~s|#photos-pagination a[href^="/photos/page/2"]|)
    end

    test "species pages are available", %{conn: conn, user: user} do
      species = observe(user, ~D[2023-05-10])

      assert conn |> get(~p"/species/#{species}") |> html_response(200)
    end
  end

  describe "layout" do
    defp query(html, selector), do: html |> LazyHTML.from_document() |> LazyHTML.query(selector)

    defp assert_no_trace_of_main_site(html) do
      assert html |> query("#standalone-header a") |> LazyHTML.attribute("href") ==
               ["/", "/lifelist", "/photos"]

      refute html |> query("title") |> LazyHTML.text() =~ "Kjogvi"

      for prefix <- ~w(/community /users /account /my /admin) do
        assert html |> query(~s|a[href^="#{prefix}"]|) |> Enum.empty?()
      end
    end

    test "pages have no trace of the main site", %{conn: conn, user: user} do
      species = observe(user, ~D[2023-05-10])

      for path <- ["/", "/lifelist", "/photos", ~p"/species/#{species}"] do
        html = conn |> get(path) |> html_response(200)

        assert_no_trace_of_main_site(html)
        assert html |> query("title") |> LazyHTML.text() |> String.trim() != ""
      end
    end

    test "error pages have no trace of the main site", %{conn: conn} do
      conn |> get("/no/such/page") |> html_response(404) |> assert_no_trace_of_main_site()

      {404, _headers, html} =
        assert_error_sent :not_found, fn -> get(conn, "/species/Parus_minor") end

      assert_no_trace_of_main_site(html)
    end

    test "the main site keeps its own header and title" do
      html = build_conn() |> get("/") |> html_response(200)

      assert html |> query("#standalone-header") |> Enum.empty?()
      assert html |> query("title") |> LazyHTML.text() =~ "Kjogvi"
    end
  end

  test "routes of the main site do not exist", %{conn: conn, user: user} do
    for path <- [
          "/community/lifelist",
          "/users/#{user.nickname}",
          "/account/login",
          "/my/lifelist",
          "/admin/users",
          "/setup"
        ] do
      assert conn |> get(path) |> response(404), "expected #{path} not to exist"
    end
  end

  test "a main site session does not log anyone in", %{conn: conn, user: user} do
    conn = conn |> login_user(user) |> get("/")

    assert html_response(conn, 200)
    assert conn.assigns.current_scope.current_user == nil
  end

  describe "site selection" do
    test "an unknown token is refused, without falling back to the main site" do
      conn = build_conn() |> put_req_header("x-standalone-token", "unknown") |> get("/")

      assert response(conn, 404) == "Not Found"
    end

    test "a revoked token is refused", %{conn: conn, user: user} do
      {:ok, _user} = StandaloneSite.revoke_token(user)

      assert conn |> get("/") |> response(404)
    end

    test "a page opened before the site was revoked cannot connect", %{conn: conn, user: user} do
      conn = get(conn, "/")
      {:ok, _user} = StandaloneSite.revoke_token(user)

      assert {:error, {:redirect, %{to: "/"}}} = live(conn)
    end

    test "standalone URLs do not exist on the main site" do
      assert build_conn() |> get("/lifelist") |> response(404)
    end
  end
end
