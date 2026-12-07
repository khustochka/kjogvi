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

    test "updates the existing account" do
      user = user_fixture()

      {:ok, created} =
        ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

      {:ok, updated} =
        ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder2"})

      assert updated.id == created.id
      assert ExternalAccounts.get_external_account(user, :birdnik).username == "birder2"
    end
  end

  test "stores credentials encrypted" do
    user = user_fixture()

    {:ok, account} =
      ExternalAccounts.save_external_account(user, :birdnik, %{
        "username" => "birder",
        "credentials" => %{"password" => "plain-secret"}
      })

    %{rows: [[stored]]} =
      Repo.query!("SELECT credentials FROM external_accounts WHERE id = $1", [account.id])

    refute stored =~ "plain-secret"

    assert ExternalAccounts.get_external_account(user, :birdnik)
           |> ExternalAccount.secret(:password) == "plain-secret"
  end

  test "accounts are per user" do
    user = user_fixture()
    other = user_fixture()

    {:ok, _} = ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

    assert ExternalAccounts.get_external_account(other, :birdnik) == nil
  end

  test "delete_external_account/1" do
    user = user_fixture()

    {:ok, account} =
      ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

    assert {:ok, _} = ExternalAccounts.delete_external_account(account)
    assert ExternalAccounts.get_external_account(user, :birdnik) == nil
  end
end
