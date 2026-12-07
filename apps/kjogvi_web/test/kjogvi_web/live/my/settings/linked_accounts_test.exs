defmodule KjogviWeb.Live.My.Settings.LinkedAccountsTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Kjogvi.AccountsFixtures

  alias Kjogvi.ExternalAccounts
  alias Kjogvi.ExternalAccounts.ExternalAccount

  test "redirects if user is not logged in", %{conn: conn} do
    assert {:error, {:redirect, %{to: path}}} = live(conn, ~p"/my/settings/linked-accounts")
    assert path == ~p"/account/login"
  end

  test "offers no Birdnik account to a user without Birdnik", %{conn: conn} do
    {:ok, lv, _html} =
      conn |> login_user(user_fixture()) |> live(~p"/my/settings/linked-accounts")

    refute has_element?(lv, "#birdnik-account")
    assert has_element?(lv, "#no-linked-accounts")
  end

  describe "Birdnik account" do
    setup %{conn: conn} do
      user = user_fixture()
      :ok = Kjogvi.Birdnik.set_enabled(user, true)
      %{conn: login_user(conn, user), user: user}
    end

    test "keeps autofill and 1Password off the fields", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/my/settings/linked-accounts")

      for id <- ["birdnik_username", "birdnik_password"] do
        assert has_element?(lv, "##{id}[autocomplete='off'][data-1p-ignore]")
      end
    end

    test "saves username and password", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/my/settings/linked-accounts")

      refute has_element?(lv, "#remove-birdnik")
      refute has_element?(lv, "#birdnik_password[placeholder]")

      lv
      |> form("#birdnik_form", %{
        "birdnik" => %{"username" => "birder", "credentials" => %{"password" => "secret"}}
      })
      |> render_submit()

      account = ExternalAccounts.get_external_account(user, :birdnik)
      assert account.username == "birder"
      assert ExternalAccount.secret(account, :password) == "secret"

      assert has_element?(lv, "#birdnik-password-saved")
      assert has_element?(lv, "#remove-birdnik")
    end

    test "never renders the saved password", %{
      conn: conn,
      user: user
    } do
      {:ok, _} =
        ExternalAccounts.save_external_account(user, :birdnik, %{
          "username" => "birder",
          "credentials" => %{"password" => "secret"}
        })

      {:ok, lv, _html} = live(conn, ~p"/my/settings/linked-accounts")

      refute lv |> element("#birdnik_password") |> render() =~ "secret"
      assert lv |> element("#birdnik_username") |> render() =~ ~s(value="birder")
      assert has_element?(lv, "#birdnik_password[placeholder='Encrypted']")
      assert has_element?(lv, "#birdnik-password-saved")
    end

    test "requires a username", %{conn: conn, user: user} do
      {:ok, lv, _html} = live(conn, ~p"/my/settings/linked-accounts")

      lv
      |> form("#birdnik_form", %{"birdnik" => %{"username" => ""}})
      |> render_submit()

      assert ExternalAccounts.get_external_account(user, :birdnik) == nil
      assert lv |> element("#birdnik_form") |> render() =~ "can&#39;t be blank"
    end

    test "removes the account", %{conn: conn, user: user} do
      {:ok, _} = ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

      {:ok, lv, _html} = live(conn, ~p"/my/settings/linked-accounts")

      lv |> element("#remove-birdnik") |> render_click()

      assert ExternalAccounts.get_external_account(user, :birdnik) == nil
      refute has_element?(lv, "#remove-birdnik")
    end
  end
end
