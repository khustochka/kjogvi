defmodule Kjogvi.Ebird.UserLocation.Query do
  @moduledoc """
  Queries for `Kjogvi.Ebird.UserLocation`.
  """

  import Ecto.Query

  alias Kjogvi.Ebird.UserLocation

  def by_user(query \\ UserLocation, user) do
    from ul in query, where: ul.user_id == ^user.id
  end

  @doc """
  The user's eBird locations keyed by `ebird_loc_id`.
  """
  def by_ebird_loc_id(query \\ UserLocation, ebird_loc_ids) do
    from ul in query, where: ul.ebird_loc_id in ^ebird_loc_ids
  end

  @doc """
  Mapped locations named in `names`, as `{{name, county, state}, location_id}`.
  """
  def mapped_by_names(query \\ UserLocation, names) do
    from ul in query,
      where: not is_nil(ul.location_id) and ul.name in ^names,
      select: {{ul.name, ul.county, ul.state}, ul.location_id}
  end
end
