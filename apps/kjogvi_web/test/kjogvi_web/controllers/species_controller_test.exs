defmodule KjogviWeb.SpeciesControllerTest do
  use KjogviWeb.ConnCase, async: true

  describe "GET /species/:slug" do
    test "shows the species", %{conn: conn} do
      species = insert(:species_page, name_sci: "Parus major")
      path = ~p"/species/#{species}"
      assert path == "/species/Parus_major"

      html = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
      assert html |> LazyHTML.query("main h1") |> LazyHTML.text() =~ "Parus major"
    end

    test "responds with 404 for an unknown species", %{conn: conn} do
      assert_error_sent :not_found, fn -> get(conn, "/species/Parus_minor") end
    end
  end
end
