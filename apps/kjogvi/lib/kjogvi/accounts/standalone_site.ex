defmodule Kjogvi.Accounts.StandaloneSite do
  @moduledoc """
  A user's standalone site: their public pages served on a separate domain as if
  it were a personal website.

  The site is identified by the user's `standalone_token`, which the reverse
  proxy attaches to requests for that domain, so the app never has to know the
  domain itself. Users without a token have no standalone site. Tokens are
  issued by administrators only.
  """

  alias Kjogvi.Accounts.User
  alias Kjogvi.Repo

  @token_bytes 24

  @doc """
  The user whose standalone site `token` identifies, or `nil`.
  """
  def get_user(token) when is_binary(token) do
    Repo.get_by(User, standalone_token: token)
  end

  @doc """
  Issues a new token for the user. A previous token stops working.
  """
  def generate_token(%User{} = user) do
    token = @token_bytes |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

    user
    |> User.standalone_token_changeset(token)
    |> Repo.update()
  end

  @doc """
  Removes the user's token, taking the standalone site down.
  """
  def revoke_token(%User{} = user) do
    user
    |> User.standalone_token_changeset(nil)
    |> Repo.update()
  end
end
