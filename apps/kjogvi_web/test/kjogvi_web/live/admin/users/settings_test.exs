defmodule KjogviWeb.Live.Admin.Users.SettingsTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Kjogvi.AccountsFixtures

  alias Kjogvi.Accounts

  test "returns 404 for a non-admin user" do
    target = user_fixture()

    conn =
      build_conn()
      |> login_user(user_fixture())
      |> get(~p"/admin/users/#{target.id}/settings")

    assert response(conn, 404)
  end

  describe "settings" do
    setup %{conn: conn} do
      %{conn: login_user(conn, admin_fixture())}
    end

    test "shows the user and their login state", %{conn: conn} do
      user = user_fixture(nickname: "birder")

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "h1", "User Settings")
      assert has_element?(lv, "#login-state", "Login enabled")
      assert has_element?(lv, "#toggle-login", "Disable login")
    end

    test "toggles Birdnik, disabled by default", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "#birdnik-state", "Birdnik disabled")
      refute has_element?(lv, "#birdnik-not-configured")

      lv |> element("#toggle-birdnik") |> render_click()

      assert has_element?(lv, "#birdnik-state", "Birdnik enabled")
      assert Kjogvi.Birdnik.enabled?(user)

      lv |> element("#toggle-birdnik", "Disable Birdnik") |> render_click()

      refute Kjogvi.Birdnik.enabled?(user)
    end

    test "reflects an already-disabled user", %{conn: conn} do
      user = user_fixture()
      Accounts.disable_user_login(user)

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "#login-state", "Login disabled")
      assert has_element?(lv, "#toggle-login", "Enable login")
    end

    test "disabling login bars the user", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      lv |> element("#toggle-login") |> render_click()

      assert has_element?(lv, "#login-state", "Login disabled")
      assert Accounts.login_disabled?(Accounts.get_user!(user.id))
    end

    test "enabling login restores the user", %{conn: conn} do
      user = user_fixture()
      Accounts.disable_user_login(user)

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      lv |> element("#toggle-login") |> render_click()

      assert has_element?(lv, "#login-state", "Login enabled")
      refute Accounts.login_disabled?(Accounts.get_user!(user.id))
    end

    test "generates, regenerates and revokes the standalone site token", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "#standalone-token-none")
      refute has_element?(lv, "#revoke-standalone-token")
      refute has_element?(lv, "#copy-standalone-token")

      lv |> element("#generate-standalone-token", "Generate token") |> render_click()

      first_token = Accounts.get_user!(user.id).standalone_token
      assert has_element?(lv, "#standalone-token", first_token)
      assert has_element?(lv, ~s|#copy-standalone-token[data-target="standalone-token"]|)

      lv |> element("#generate-standalone-token", "Regenerate token") |> render_click()

      second_token = Accounts.get_user!(user.id).standalone_token
      assert second_token != first_token
      assert has_element?(lv, "#standalone-token", second_token)

      lv |> element("#revoke-standalone-token") |> render_click()

      assert has_element?(lv, "#standalone-token-none")
      assert Accounts.get_user!(user.id).standalone_token == nil
    end

    test "shows the user's default taxonomy read-only", %{conn: conn} do
      user = user_fixture(default_book_signature: "clements/v2023")

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "#taxonomy-value", "clements/v2023")
      refute has_element?(lv, "#default-taxonomy form")
      refute has_element?(lv, "#default-taxonomy select")
      refute has_element?(lv, "#default-taxonomy button")
    end

    test "shows a placeholder when the user has no default taxonomy", %{conn: conn} do
      user = user_fixture(default_book_signature: nil)

      {:ok, lv, _html} = live(conn, ~p"/admin/users/#{user.id}/settings")

      assert has_element?(lv, "#taxonomy-value", "None")
    end
  end
end
