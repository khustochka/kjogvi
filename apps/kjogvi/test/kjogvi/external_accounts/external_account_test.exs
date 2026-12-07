defmodule Kjogvi.ExternalAccounts.ExternalAccountTest do
  use ExUnit.Case, async: true

  alias Kjogvi.ExternalAccounts.ExternalAccount

  describe "changeset/2" do
    test "keeps only the service's secrets, dropping blank ones" do
      changeset =
        ExternalAccount.changeset(%ExternalAccount{service: :flickr}, %{
          "username" => "12345@N00",
          "credentials" => %{
            "access_token" => "token",
            "access_secret" => "",
            "password" => "not a flickr secret"
          }
        })

      account = Ecto.Changeset.apply_changes(changeset)
      assert account.username == "12345@N00"
      assert account.credentials == %{"access_token" => "token"}
    end

    test "preserves stored secrets that are left blank" do
      account = %ExternalAccount{service: :birdnik, credentials: %{"password" => "secret"}}

      changeset =
        ExternalAccount.changeset(account, %{
          "username" => "birder",
          "credentials" => %{"password" => ""}
        })

      assert Ecto.Changeset.apply_changes(changeset).credentials == %{"password" => "secret"}
    end

    test "replaces a stored secret with a new one" do
      account = %ExternalAccount{service: :birdnik, credentials: %{"password" => "old"}}

      changeset =
        ExternalAccount.changeset(account, %{"credentials" => %{"password" => "new"}})

      assert Ecto.Changeset.apply_changes(changeset).credentials == %{"password" => "new"}
    end
  end

  test "secret/2 reads a secret by name" do
    account = %ExternalAccount{service: :birdnik, credentials: %{"password" => "secret"}}

    assert ExternalAccount.secret(account, :password) == "secret"
    assert ExternalAccount.secret(%ExternalAccount{service: :birdnik}, :password) == nil
  end

  test "service_name/1" do
    assert ExternalAccount.service_name(%ExternalAccount{service: :flickr}) == "Flickr"
  end
end
