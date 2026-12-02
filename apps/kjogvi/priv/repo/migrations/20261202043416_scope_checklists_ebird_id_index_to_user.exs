defmodule Kjogvi.Repo.Migrations.ScopeChecklistsEbirdIdIndexToUser do
  use Ecto.Migration

  def change do
    drop index(:checklists, [:ebird_id], unique: true, where: "ebird_id IS NOT NULL")

    create index(:checklists, [:user_id, :ebird_id],
             unique: true,
             where: "ebird_id IS NOT NULL"
           )
  end
end
