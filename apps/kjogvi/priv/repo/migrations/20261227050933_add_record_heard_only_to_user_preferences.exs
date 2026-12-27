defmodule Kjogvi.Repo.Migrations.AddRecordHeardOnlyToUserPreferences do
  use Ecto.Migration

  def change do
    alter table(:user_preferences) do
      add :record_heard_only, :boolean, null: false, default: true
    end
  end
end
