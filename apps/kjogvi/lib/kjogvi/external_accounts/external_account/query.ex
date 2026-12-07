defmodule Kjogvi.ExternalAccounts.ExternalAccount.Query do
  @moduledoc """
  Queries for external accounts.
  """

  import Ecto.Query

  alias Kjogvi.Accounts.User
  alias Kjogvi.ExternalAccounts.ExternalAccount

  def by_user(query \\ ExternalAccount, %User{id: user_id}) do
    where(query, [a], a.user_id == ^user_id)
  end

  def by_service(query \\ ExternalAccount, service) when is_atom(service) do
    where(query, [a], a.service == ^service)
  end

  def order_by_service(query \\ ExternalAccount) do
    order_by(query, [a], asc: a.service)
  end
end
