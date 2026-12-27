defmodule Kjogvi.Repo.Migrations.AddChecklistOptionsToUserPreferences do
  use Ecto.Migration

  def change do
    alter table(:user_preferences) do
      add :record_motorless, :boolean, null: false, default: true
      add :record_ebird_complete, :boolean, null: false, default: true
    end
  end
end
