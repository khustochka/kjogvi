defmodule Kjogvi.Vault do
  @moduledoc """
  Cloak vault encrypting sensitive columns (see `Kjogvi.Encrypted.*` types).
  Ciphers come from `config :kjogvi, Kjogvi.Vault`.
  """

  use Cloak.Vault, otp_app: :kjogvi
end
