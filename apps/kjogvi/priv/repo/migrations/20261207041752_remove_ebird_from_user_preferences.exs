defmodule Kjogvi.Repo.Migrations.RemoveEbirdFromUserPreferences do
  use Ecto.Migration

  def change do
    alter table(:user_preferences) do
      remove :ebird, :map
    end
  end
end
