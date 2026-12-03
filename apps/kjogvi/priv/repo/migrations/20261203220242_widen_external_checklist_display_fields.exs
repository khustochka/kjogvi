defmodule Kjogvi.Repo.Migrations.WidenExternalChecklistDisplayFields do
  use Ecto.Migration

  def change do
    alter table(:external_checklists) do
      modify :time, :text, from: :string
      modify :location_name, :text, from: :string
      modify :county, :text, from: :string
      modify :state_prov, :text, from: :string
      modify :url, :text, from: :string
    end
  end
end
