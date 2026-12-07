defmodule Kjogvi.ExternalAccounts do
  @moduledoc """
  Users' accounts on third-party services (`ExternalAccount`): a plain
  username plus the service's secrets.
  """

  alias Kjogvi.Accounts.User
  alias Kjogvi.ExternalAccounts.ExternalAccount
  alias Kjogvi.ExternalAccounts.ExternalAccount.Query
  alias Kjogvi.Repo

  def list_external_accounts(%User{} = user) do
    Query.by_user(user)
    |> Query.order_by_service()
    |> Repo.all()
  end

  def get_external_account(%User{} = user, service) do
    Query.by_user(user)
    |> Query.by_service(service)
    |> Repo.one()
  end

  @doc """
  The user's saved account on `service`, or a new unsaved one.
  """
  def get_or_build_external_account(%User{} = user, service) do
    get_external_account(user, service) || %ExternalAccount{user_id: user.id, service: service}
  end

  def change_external_account(%ExternalAccount{} = account, attrs \\ %{}) do
    ExternalAccount.changeset(account, attrs)
  end

  @doc """
  Creates or updates the user's account on `service`; see
  `ExternalAccount.changeset/2` for how secrets are merged.
  """
  def save_external_account(%User{} = user, service, attrs) do
    user
    |> get_or_build_external_account(service)
    |> ExternalAccount.changeset(attrs)
    |> Repo.insert_or_update()
  end

  def delete_external_account(%ExternalAccount{} = account) do
    Repo.delete(account)
  end
end
