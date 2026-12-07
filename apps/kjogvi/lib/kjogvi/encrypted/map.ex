defmodule Kjogvi.Encrypted.Map do
  @moduledoc """
  A map stored encrypted as JSON in a `bytea` column. Keys load as strings.
  """

  use Cloak.Ecto.Map, vault: Kjogvi.Vault
end
