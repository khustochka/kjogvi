defmodule Kjogvi.Repo.Migrations.LinkExternalChecklistsToChecklists do
  use Ecto.Migration

  def up do
    alter table(:external_checklists) do
      add :checklist_id, references(:checklists, on_delete: :delete_all)
    end

    create index(:external_checklists, [:checklist_id])

    execute """
    UPDATE external_checklists ec
    SET checklist_id = c.id
    FROM checklists c
    WHERE ec.status = 'imported' AND c.user_id = ec.user_id AND c.ebird_id = ec.external_id
    """

    # Their checklists were deleted.
    execute "DELETE FROM external_checklists WHERE status = 'imported' AND checklist_id IS NULL"
  end

  def down do
    alter table(:external_checklists) do
      remove :checklist_id
    end
  end
end
