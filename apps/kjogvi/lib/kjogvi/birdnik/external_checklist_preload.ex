defmodule Kjogvi.Birdnik.ExternalChecklistPreload do
  @moduledoc """
  When the user's external checklists were last preloaded from Birdnik; one row
  per user.
  """

  use Kjogvi.Schema

  schema "external_checklist_preloads" do
    field :preloaded_at, :utc_datetime_usec

    belongs_to :user, Kjogvi.Accounts.User
  end
end
