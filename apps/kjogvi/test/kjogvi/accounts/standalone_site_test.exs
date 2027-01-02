defmodule Kjogvi.Accounts.StandaloneSiteTest do
  use Kjogvi.DataCase, async: true

  import Kjogvi.AccountsFixtures

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.StandaloneSite

  test "a generated token identifies its user" do
    _other = user_fixture()
    user = user_fixture()

    {:ok, %{standalone_token: token}} = StandaloneSite.generate_token(user)

    assert StandaloneSite.get_user(token).id == user.id
  end

  test "an unknown token identifies no one" do
    _user = user_fixture()

    assert StandaloneSite.get_user("unknown") == nil
  end

  test "regenerating invalidates the previous token" do
    {:ok, %{standalone_token: old} = user} = StandaloneSite.generate_token(user_fixture())
    {:ok, %{standalone_token: new}} = StandaloneSite.generate_token(user)

    assert StandaloneSite.get_user(old) == nil
    assert StandaloneSite.get_user(new).id == user.id
  end

  test "revoking removes the token" do
    {:ok, %{standalone_token: token} = user} = StandaloneSite.generate_token(user_fixture())
    {:ok, _user} = StandaloneSite.revoke_token(user)

    assert StandaloneSite.get_user(token) == nil
    assert Accounts.get_user!(user.id).standalone_token == nil
  end

  test "users cannot set the token through their profile settings" do
    {:ok, user} =
      Accounts.update_user_profile_settings(user_fixture(), %{
        "display_name" => "Birder",
        "standalone_token" => "chosen"
      })

    assert user.display_name == "Birder"
    assert user.standalone_token == nil
  end
end
