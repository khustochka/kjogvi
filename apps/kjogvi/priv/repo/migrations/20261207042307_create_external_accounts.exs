defmodule Kjogvi.Repo.Migrations.CreateExternalAccounts do
  use Ecto.Migration

  def change do
    create table(:external_accounts) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :service, :string, null: false
      add :username, :string
      add :credentials, :map, null: false, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:external_accounts, [:user_id, :service])
  end
end
