defmodule Kjogvi.Accounts.UserPreferencesTest do
  use Kjogvi.DataCase, async: true

  import Kjogvi.AccountsFixtures

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.UserPreferences

  describe "changeset/2" do
    test "casts logbook_settings" do
      changeset =
        UserPreferences.changeset(%UserPreferences{}, %{
          "logbook_settings" => %{
            "0" => %{"location_id" => "", "life" => "true", "year" => "false"},
            "1" => %{"location_id" => "42", "life" => "true", "year" => "true"}
          }
        })

      assert changeset.valid?
      settings = Ecto.Changeset.apply_changes(changeset).logbook_settings
      assert length(settings) == 2

      world = Enum.find(settings, &is_nil(&1.location_id))
      assert world.life == true
      assert world.year == false

      loc = Enum.find(settings, &(&1.location_id == 42))
      assert loc.life == true
      assert loc.year == true
    end
  end

  describe "Accounts.update_user_preferences/2" do
    test "creates the preferences row lazily on first save" do
      user = user_fixture()
      refute Repo.get_by(UserPreferences, user_id: user.id)

      {:ok, _updated} =
        Accounts.update_user_preferences(user, %{
          "preferences" => %{
            "logbook_settings" => %{
              "0" => %{"location_id" => "", "life" => "false", "year" => "true"}
            }
          }
        })

      assert %UserPreferences{logbook_settings: [%{life: false, year: true}]} =
               Repo.get_by(UserPreferences, user_id: user.id)
    end

    test "ignores default_book_signature" do
      user = user_fixture(%{default_book_signature: "ebird/v2024"})

      {:ok, updated} =
        Accounts.update_user_preferences(user, %{
          "default_book_signature" => "aba/v8",
          "preferences" => %{
            "logbook_settings" => %{
              "0" => %{"location_id" => "", "life" => "false", "year" => "true"}
            }
          }
        })

      assert updated.default_book_signature == "ebird/v2024"
    end

    test "updates an existing preferences row" do
      user = user_fixture()

      {:ok, _} =
        Accounts.update_user_preferences(user, %{
          "preferences" => %{
            "logbook_settings" => %{
              "0" => %{"location_id" => "", "life" => "true", "year" => "false"}
            }
          }
        })

      {:ok, _} =
        Accounts.update_user_preferences(user, %{
          "preferences" => %{
            "logbook_settings" => %{
              "0" => %{"location_id" => "", "life" => "false", "year" => "true"}
            }
          }
        })

      preferences = Repo.get_by(UserPreferences, user_id: user.id)
      assert [%{location_id: nil, life: false, year: true}] = preferences.logbook_settings
    end
  end

  describe "Accounts.get_user_preferences/1" do
    test "returns defaults with World logbook enabled when the user has no preferences row" do
      user = user_fixture()

      assert %UserPreferences{
               id: nil,
               logbook_settings: [%{location_id: nil, life: true, year: true}]
             } = Accounts.get_user_preferences(user)
    end

    test "returns the saved row" do
      user = user_fixture()

      {:ok, _} =
        Accounts.update_user_preferences(user, %{
          "preferences" => %{
            "logbook_settings" => %{
              "0" => %{"location_id" => "", "life" => "false", "year" => "true"}
            }
          }
        })

      assert %UserPreferences{logbook_settings: [%{life: false, year: true}]} =
               Accounts.get_user_preferences(user)
    end
  end
end
