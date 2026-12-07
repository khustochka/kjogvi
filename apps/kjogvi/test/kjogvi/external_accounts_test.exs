defmodule Kjogvi.ExternalAccountsTest do
  use Kjogvi.DataCase, async: true

  import Kjogvi.AccountsFixtures

  alias Kjogvi.ExternalAccounts
  alias Kjogvi.ExternalAccounts.ExternalAccount

  describe "save_external_account/3" do
    test "creates the account on first save" do
      user = user_fixture()

      assert {:ok, %ExternalAccount{}} =
               ExternalAccounts.save_external_account(user, :birdnik, %{
                 "username" => "birder",
                 "credentials" => %{"password" => "secret"}
               })

      account = ExternalAccounts.get_external_account(user, :birdnik)
      assert account.username == "birder"
      assert ExternalAccount.secret(account, :password) == "secret"
    end

    test "updates the existing account, keeping a secret left blank" do
      user = user_fixture()

      {:ok, _} =
        ExternalAccounts.save_external_account(user, :birdnik, %{
          "username" => "birder",
          "credentials" => %{"password" => "secret"}
        })

      {:ok, _} =
        ExternalAccounts.save_external_account(user, :birdnik, %{
          "username" => "birder2",
          "credentials" => %{"password" => ""}
        })

      assert [account] = ExternalAccounts.list_external_accounts(user)
      assert account.username == "birder2"
      assert ExternalAccount.secret(account, :password) == "secret"
    end
  end

  test "accounts are per user" do
    user = user_fixture()
    other = user_fixture()

    {:ok, _} = ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

    assert ExternalAccounts.get_external_account(other, :birdnik) == nil
    assert ExternalAccounts.list_external_accounts(other) == []
  end

  test "list_external_accounts/1 orders by service" do
    user = user_fixture()

    {:ok, _} = ExternalAccounts.save_external_account(user, :flickr, %{"username" => "f"})
    {:ok, _} = ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "b"})

    assert [:birdnik, :flickr] =
             user |> ExternalAccounts.list_external_accounts() |> Enum.map(& &1.service)
  end

  test "delete_external_account/1" do
    user = user_fixture()

    {:ok, account} =
      ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

    assert {:ok, _} = ExternalAccounts.delete_external_account(account)
    assert ExternalAccounts.get_external_account(user, :birdnik) == nil
  end
end
