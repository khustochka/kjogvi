defmodule Kjogvi.ExternalAccounts.ExternalAccount do
  @moduledoc """
  A user's account on a third-party service, one per user and service.

  `username` is the user's plain identifier on the service (a username or a
  user id). `credentials` holds only the service's secrets, keyed by the names
  in `@services`, and is stored encrypted (`Kjogvi.Encrypted.Map`).
  """

  use Kjogvi.Schema
  import Ecto.Changeset

  alias Kjogvi.Util.Presence

  @services %{
    birdnik: %{name: "Birdnik", secrets: [:password]},
    flickr: %{name: "Flickr", secrets: [:access_token, :access_secret]}
  }

  @type t :: %__MODULE__{}

  schema "external_accounts" do
    field :service, Ecto.Enum, values: Map.keys(@services)
    field :username, :string
    # Validating the default would encrypt it at compile time, before the vault runs.
    field :credentials, Kjogvi.Encrypted.Map,
      default: %{},
      redact: true,
      skip_default_validation: true

    belongs_to :user, Kjogvi.Accounts.User

    timestamps()
  end

  def secret(%__MODULE__{credentials: credentials}, field) when is_atom(field) do
    Map.get(credentials, Atom.to_string(field))
  end

  @doc """
  Casts `username` and merges `"credentials"` into the stored secrets.

  Secrets the service does not define are dropped, and blank ones are ignored,
  so a form that never shows a stored secret does not erase it.
  """
  def changeset(account, attrs) do
    account
    |> cast(attrs, [:username])
    |> merge_credentials(attrs)
    |> validate_required([:service, :username])
    |> unique_constraint([:user_id, :service])
  end

  defp merge_credentials(changeset, attrs) do
    allowed = Enum.map(@services[changeset.data.service].secrets, &Atom.to_string/1)

    secrets =
      for {field, value} <- Map.get(attrs, "credentials", %{}),
          field in allowed,
          Presence.present?(value),
          into: %{},
          do: {field, value}

    put_change(changeset, :credentials, Map.merge(changeset.data.credentials, secrets))
  end
end
