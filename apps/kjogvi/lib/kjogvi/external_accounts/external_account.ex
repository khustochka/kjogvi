defmodule Kjogvi.ExternalAccounts.ExternalAccount do
  @moduledoc """
  A user's account on a third-party service, one per user and service.

  `username` is the user's plain identifier on the service (a username or a
  user id). `credentials` holds only the service's secrets, keyed by the names
  listed in `services/0`; it is meant to be stored encrypted.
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
    field :credentials, :map, default: %{}, redact: true

    belongs_to :user, Kjogvi.Accounts.User

    timestamps()
  end

  def services, do: @services

  def service_name(%__MODULE__{service: service}), do: Map.fetch!(@services, service).name

  def secret_fields(%__MODULE__{service: service}), do: Map.fetch!(@services, service).secrets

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
    incoming = Map.get(attrs, "credentials") || Map.get(attrs, :credentials) || %{}
    allowed = changeset.data |> secret_fields() |> Enum.map(&Atom.to_string/1)

    secrets =
      for {field, value} <- incoming,
          field = to_string(field),
          field in allowed,
          Presence.present?(value),
          into: %{},
          do: {field, value}

    put_change(changeset, :credentials, Map.merge(changeset.data.credentials, secrets))
  end
end
