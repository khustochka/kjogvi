defmodule KjogviWeb.Paths.UserPath do
  @moduledoc """
  Paths of a user's public pages, and of their community counterparts.
  """

  use KjogviWeb, :verified_routes

  alias KjogviWeb.Paths.StandalonePath

  @doc """
  The home page of the scope's subject user.
  """
  def user_home_path(%{area: :user, standalone: true}), do: StandalonePath.home()
  def user_home_path(%{area: :user, subject_user: user}), do: ~p"/users/#{user.nickname}"

  @doc """
  The photo gallery of the scope's area.
  """
  def photos_path(scope, page \\ 1)

  def photos_path(%{area: :user, standalone: true}, page), do: StandalonePath.photos(page)

  def photos_path(%{area: :user, subject_user: %{nickname: nickname}}, 1),
    do: ~p"/users/#{nickname}/photos"

  def photos_path(%{area: :user, subject_user: %{nickname: nickname}}, page),
    do: ~p"/users/#{nickname}/photos/page/#{page}"

  def photos_path(%{area: :community}, 1), do: ~p"/community/photos"
  def photos_path(%{area: :community}, page), do: ~p"/community/photos/page/#{page}"
end
