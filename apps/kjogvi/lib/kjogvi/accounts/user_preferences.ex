defmodule Kjogvi.Accounts.UserPreferences do
  @moduledoc """
  Behavioral per-user settings: logbook settings.

  A row is created lazily on the first preferences save; users without one are
  represented by a default struct (see `Kjogvi.Accounts.get_user_preferences/1`).
  """

  use Kjogvi.Schema
  import Ecto.Changeset

  alias Kjogvi.Accounts.UserPreferences.LogbookSetting

  @type t :: %__MODULE__{}

  schema "user_preferences" do
    embeds_many :logbook_settings, LogbookSetting, on_replace: :delete

    belongs_to :user, Kjogvi.Accounts.User

    timestamps()
  end

  @doc """
  Defaults for users without a saved preferences row: logbook enabled for the
  World scope (life and year lists).
  """
  def default do
    %__MODULE__{logbook_settings: [%LogbookSetting{location_id: nil, life: true, year: true}]}
  end

  def changeset(preferences, attrs) do
    preferences
    |> cast(attrs, [])
    |> cast_embed(:logbook_settings)
  end
end
