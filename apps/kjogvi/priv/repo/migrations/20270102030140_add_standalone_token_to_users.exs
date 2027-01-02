defmodule Kjogvi.Repo.Migrations.AddStandaloneTokenToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :standalone_token, :string
    end

    create unique_index(:users, [:standalone_token])
  end
end
