defmodule KjogviWeb.Live.My.Imports.BirdnikTest do
  use KjogviWeb.ConnCase, async: true

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import Kjogvi.Factory

  alias Kjogvi.Birdnik
  alias Kjogvi.Birdnik.ExternalChecklist
  alias Kjogvi.Repo

  setup %{conn: conn} do
    admin = Kjogvi.AccountsFixtures.admin_fixture()
    :ok = Birdnik.set_enabled(admin, true)

    {:ok, _} =
      Kjogvi.ExternalAccounts.save_external_account(admin, :birdnik, %{
        "username" => "birder",
        "credentials" => %{"password" => "secret"}
      })

    %{conn: login_user(conn, admin), admin: admin}
  end

  # Broadcasts reach the component through `send_update/3`, a message the LiveView
  # sends itself; a second render waits for it.
  defp flush_render(lv) do
    _ = render(lv)
    render(lv)
  end

  defp external_checklist(user, attrs \\ %{}) do
    Repo.insert!(
      struct(
        %ExternalChecklist{
          user_id: user.id,
          external_id: "S#{System.unique_integer([:positive])}",
          time: "23 Sep 2026 7:15 AM",
          location_name: "Brovary"
        },
        attrs
      )
    )
  end

  test "is not shown to a user without Birdnik", %{conn: conn, admin: admin} do
    :ok = Birdnik.set_enabled(admin, false)
    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    refute has_element?(lv, "#birdnik-preload")
  end

  test "is shown to a non-admin with Birdnik", %{conn: conn} do
    user = Kjogvi.AccountsFixtures.user_fixture()
    :ok = Birdnik.set_enabled(user, true)

    {:ok, lv, _html} = conn |> login_user(user) |> live(~p"/my/imports")

    assert has_element?(lv, "#birdnik-preload")
  end

  test "lists reviewable checklists", %{conn: conn, admin: admin} do
    checklist =
      external_checklist(admin, %{
        county: "Brovarskyi",
        state_prov: "Kyiv Oblast",
        country: "Ukraine"
      })

    imported = external_checklist(admin, %{status: :imported})

    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    assert has_element?(lv, "#birdnik-checklist-#{checklist.id}", checklist.external_id)
    assert has_element?(lv, "#birdnik-checklist-#{checklist.id}", "Brovary")

    assert has_element?(
             lv,
             "#birdnik-checklist-#{checklist.id}",
             "Brovarskyi, Kyiv Oblast, Ukraine"
           )

    refute has_element?(lv, "#birdnik-checklist-#{imported.id}")
  end

  test "keeps only the location pickers in the tab order", %{conn: conn, admin: admin} do
    checklist = external_checklist(admin)

    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    row = "#birdnik-checklist-#{checklist.id}"
    assert has_element?(lv, "#{row} a[tabindex='-1']", checklist.external_id)

    assert has_element?(
             lv,
             "#{row} #birdnik-location-#{checklist.id}[aria-label='Location for #{checklist.external_id}']"
           )
  end

  test "links to a new location named after the preloaded one", %{conn: conn, admin: admin} do
    checklist = external_checklist(admin, %{location_name: "Zhukiv Island"})

    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    assert has_element?(
             lv,
             "#birdnik-checklist-#{checklist.id}-new-location[href='/my/locations/new?name_en=Zhukiv+Island&slug=zhukiv-island']"
           )
  end

  test "saves a picked location", %{conn: conn, admin: admin} do
    checklist = external_checklist(admin)
    location = insert(:location, name_en: "Zhukiv Island")

    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    lv |> element("#birdnik-location-#{checklist.id}") |> render_keyup(%{"value" => "Zhukiv"})
    lv |> element("#birdnik-location-#{checklist.id}-result-0") |> render_click()
    flush_render(lv)

    assert Repo.reload!(checklist).location_id == location.id
  end

  test "requests a preload with the callback URL", %{conn: conn, admin: admin} do
    test_pid = self()

    Req.Test.stub(Birdnik.Client, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:requested, conn.request_path, Jason.decode!(body)})
      Plug.Conn.send_resp(conn, 202, "")
    end)

    {:ok, lv, _html} = live(conn, ~p"/my/imports")
    Req.Test.allow(Birdnik.Client, self(), lv.pid)

    lv |> element("#birdnik-preload") |> render_click()

    assert_received {:requested, "/preloads", %{"callback_url" => callback_url}}
    assert String.ends_with?(callback_url, "/api/external_checklists/users/#{admin.id}/preloads")
    assert has_element?(lv, "#birdnik-message", "Waiting for Birdnik to preload the checklists")
  end

  # The timeout is the LiveView's own delayed `{:birdnik, :preload_timeout, attempt}`
  # message, sent here directly; attempts count the preload requests from 1.
  test "reports a preload Birdnik does not answer", %{conn: conn, admin: admin} do
    Req.Test.stub(Birdnik.Client, &Plug.Conn.send_resp(&1, 202, ""))

    {:ok, lv, _html} = live(conn, ~p"/my/imports")
    Req.Test.allow(Birdnik.Client, self(), lv.pid)

    lv |> element("#birdnik-preload") |> render_click()
    lv |> element("#birdnik-preload") |> render_click()

    send(lv.pid, {:birdnik, :preload_timeout, 1})
    flush_render(lv)
    assert has_element?(lv, "#birdnik-message", "Waiting for Birdnik to preload the checklists")

    send(lv.pid, {:birdnik, :preload_timeout, 2})
    flush_render(lv)
    assert has_element?(lv, "#birdnik-message", "Birdnik has not answered the preload request")

    {:ok, _} = Birdnik.apply_preload(admin, [])
    flush_render(lv)
    assert has_element?(lv, "#birdnik-message", "Preload done: 0 checklists.")
  end

  test "ignores the timeout of an answered preload", %{conn: conn, admin: admin} do
    Req.Test.stub(Birdnik.Client, &Plug.Conn.send_resp(&1, 202, ""))

    {:ok, lv, _html} = live(conn, ~p"/my/imports")
    Req.Test.allow(Birdnik.Client, self(), lv.pid)

    lv |> element("#birdnik-preload") |> render_click()
    {:ok, _} = Birdnik.apply_preload(admin, [])
    flush_render(lv)

    send(lv.pid, {:birdnik, :preload_timeout, 1})
    flush_render(lv)
    assert has_element?(lv, "#birdnik-message", "Preload done: 0 checklists.")
  end

  test "shows a failed request", %{conn: conn} do
    Req.Test.stub(Birdnik.Client, &Plug.Conn.send_resp(&1, 500, ""))

    {:ok, lv, _html} = live(conn, ~p"/my/imports")
    Req.Test.allow(Birdnik.Client, self(), lv.pid)

    lv |> element("#birdnik-preload") |> render_click()

    assert has_element?(
             lv,
             "#birdnik-message",
             "Preload request failed: Birdnik responded with 500."
           )
  end

  test "requests import of checklists with a location", %{conn: conn, admin: admin} do
    checklist = external_checklist(admin, %{location_id: insert(:location).id})
    Req.Test.stub(Birdnik.Client, &Plug.Conn.send_resp(&1, 202, ""))

    {:ok, lv, _html} = live(conn, ~p"/my/imports")
    Req.Test.allow(Birdnik.Client, self(), lv.pid)

    lv |> form("#birdnik-import-form") |> render_submit()

    assert has_element?(lv, "#birdnik-message", "Import of 1 checklists requested.")
    assert has_element?(lv, "#birdnik-checklist-#{checklist.id}-status", "Requested")
  end

  test "follows preload and checklist updates", %{conn: conn, admin: admin} do
    checklist = external_checklist(admin)
    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    Birdnik.import_checklist(admin, checklist.external_id, {:error, "Not found"})
    flush_render(lv)

    status = "#birdnik-checklist-#{checklist.id}-status"
    assert has_element?(lv, status, "Failed")
    assert has_element?(lv, status, "Birdnik could not fetch the checklist from eBird.")

    {:ok, _} = Birdnik.apply_preload(admin, [%{"external_id" => "S99", "location" => "Kyiv"}])
    flush_render(lv)
    assert has_element?(lv, "#birdnik-message", "Preload done: 1 checklists.")
    refute has_element?(lv, "#birdnik-last-preload", "unknown")
    assert has_element?(lv, "#birdnik-checklists tr", "Kyiv")
  end

  test "links an imported checklist", %{conn: conn, admin: admin} do
    external = external_checklist(admin)
    checklist = insert(:checklist, user: admin)
    {:ok, lv, _html} = live(conn, ~p"/my/imports")

    send(
      lv.pid,
      {:birdnik, :checklist_updated, %{external | status: :imported, checklist_id: checklist.id}}
    )

    flush_render(lv)

    assert has_element?(
             lv,
             "#birdnik-checklist-#{external.id}-link[href='/my/checklists/#{checklist.id}']",
             "Checklist ##{checklist.id}"
           )
  end
end
