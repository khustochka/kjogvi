defmodule Kjogvi.Repo.Migrations.AddCountryToExternalChecklists do
  use Ecto.Migration

  def change do
    alter table(:external_checklists) do
      add :country, :text
    end
  end
end
