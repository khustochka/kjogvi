defmodule KjogviWeb.Api.ExternalChecklistsControllerTest do
  use KjogviWeb.ConnCase, async: true

  @moduletag :capture_log

  import Kjogvi.Factory

  alias Kjogvi.Birdnik.ExternalChecklist
  alias Kjogvi.Repo

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer birdnik-callback-token")

    %{conn: conn, user: Kjogvi.AccountsFixtures.user_fixture()}
  end

  defp external_checklist(user, attrs \\ %{}) do
    Repo.insert!(struct(%ExternalChecklist{user_id: user.id, external_id: "S1"}, attrs))
  end

  describe "authentication" do
    test "rejects a wrong token", %{conn: conn, user: user} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer wrong")
        |> post(~p"/api/external_checklists/users/#{user.id}/preloads", %{checklists: []})

      assert json_response(conn, 401)
    end

    test "rejects a missing token", %{user: user} do
      conn =
        post(build_conn(), ~p"/api/external_checklists/users/#{user.id}/preloads", %{
          checklists: []
        })

      assert json_response(conn, 401)
    end
  end

  describe "POST preloads" do
    test "stores the checklists", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/preloads", %{
          checklists: [%{external_id: "S1", time: "23 Sep 2026 7:15 AM", location: "Brovary"}]
        })

      assert json_response(conn, 200) == %{"upserted" => 1}

      assert [%{external_id: "S1", location_name: "Brovary"}] =
               Kjogvi.Birdnik.list_reviewable(user)
    end

    test "broadcasts an error", %{conn: conn, user: user} do
      Kjogvi.Birdnik.subscribe(user)

      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/preloads", %{
          error: "eBird is down"
        })

      assert json_response(conn, 200)
      assert_received {:birdnik, :preload_failed, "Birdnik could not load checklists from eBird."}
    end

    test "rejects malformed checklists", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/preloads", %{
          checklists: [%{external_id: "S1", time: 715}]
        })

      assert json_response(conn, 422) == %{
               "error" => "Birdnik sent checklists in an unexpected format."
             }

      assert Kjogvi.Birdnik.list_reviewable(user) == []
    end

    test "requires checklists or error", %{conn: conn, user: user} do
      conn = post(conn, ~p"/api/external_checklists/users/#{user.id}/preloads", %{})
      assert json_response(conn, 400)
    end
  end

  describe "POST checklists" do
    test "imports a checklist", %{conn: conn, user: user} do
      book = Ornitho.Factory.insert(:book)
      Ornitho.Factory.insert(:taxon, book: book, name_en: "Mallard", code: "mallar3")

      {:ok, user} =
        Kjogvi.Accounts.set_default_book_signature(user, "#{book.slug}/#{book.version}")

      external_checklist(user, %{location_id: insert(:location).id})

      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/checklists", %{
          external_id: "S1",
          checklist: %{
            observ_date: "2026-09-19",
            protocol: "Incidental",
            observations: [
              %{name: "Mallard", species_code: "mallar3", count: "2", obs_id: "OBS1"}
            ]
          }
        })

      assert json_response(conn, 200) == %{"status" => "imported"}
    end

    test "records a fetch error", %{conn: conn, user: user} do
      external_checklist(user, %{location_id: insert(:location).id})

      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/checklists", %{
          external_id: "S1",
          error: "Not found"
        })

      assert %{"status" => "failed"} = json_response(conn, 422)
    end

    test "responds 404 for an unknown checklist", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/checklists", %{
          external_id: "S0",
          error: "x"
        })

      assert json_response(conn, 404)
    end

    test "answers a repeated delivery of an imported checklist as imported", %{
      conn: conn,
      user: user
    } do
      external_checklist(user, %{status: :imported})

      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/checklists", %{
          external_id: "S1",
          checklist: %{observ_date: "2026-09-19", observations: []}
        })

      assert json_response(conn, 200) == %{"status" => "imported"}
    end

    test "requires checklist or error", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/external_checklists/users/#{user.id}/checklists", %{external_id: "S1"})

      assert json_response(conn, 400)
    end
  end
end
