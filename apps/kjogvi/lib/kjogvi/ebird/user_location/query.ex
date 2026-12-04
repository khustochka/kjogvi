defmodule Kjogvi.Ebird.UserLocation.Query do
  @moduledoc """
  Queries for `Kjogvi.Ebird.UserLocation`.
  """

  import Ecto.Query

  alias Kjogvi.Ebird.UserLocation
  alias Kjogvi.Geo.EbirdLocation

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
  Mapped locations named in `names`, as `{{name, county, state_name}, location_id}`:
  the state/province by the name of its eBird region, as eBird displays it.
  """
  def mapped_by_names(query \\ UserLocation, names) do
    from ul in query,
      left_join: e in EbirdLocation,
      on: e.code == ul.state,
      where: not is_nil(ul.location_id) and ul.name in ^names,
      select: {{ul.name, ul.county, e.name}, ul.location_id}
  end
end
