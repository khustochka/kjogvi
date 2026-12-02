defmodule Kjogvi.Repo.Migrations.CreateExternalChecklistPreloads do
  use Ecto.Migration

  def change do
    create table(:external_checklist_preloads) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :preloaded_at, :utc_datetime_usec, null: false
    end

    create unique_index(:external_checklist_preloads, [:user_id])
  end
end
