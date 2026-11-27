defmodule Kjogvi.Repo.Migrations.CreateExternalChecklists do
  use Ecto.Migration

  def change do
    create table(:external_checklists) do
      add :external_id, :string, null: false
      add :time, :string
      add :location_name, :string
      add :county, :string
      add :state_prov, :string
      add :url, :string
      add :status, :string, null: false, default: "pending"
      add :error, :text

      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :location_id, references(:locations, on_delete: :nilify_all)

      timestamps()
    end

    create unique_index(:external_checklists, [:user_id, :external_id])
    create index(:external_checklists, [:location_id])
  end
end
