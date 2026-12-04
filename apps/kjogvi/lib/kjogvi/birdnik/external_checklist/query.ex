defmodule Kjogvi.Birdnik.ExternalChecklist.Query do
  @moduledoc """
  Queries for `Kjogvi.Birdnik.ExternalChecklist`.
  """

  import Ecto.Query

  alias Kjogvi.Birdnik.ExternalChecklist

  def base, do: from(ec in ExternalChecklist, as: :external_checklist)

  def by_user(query, %{id: user_id}) do
    from [external_checklist: ec] in query, where: ec.user_id == ^user_id
  end

  def by_ids(query, ids) do
    from [external_checklist: ec] in query, where: ec.id in ^ids
  end

  def by_external_id(query, external_id) do
    from [external_checklist: ec] in query, where: ec.external_id == ^external_id
  end

  def reviewable(query) do
    from [external_checklist: ec] in query, where: ec.status != :imported
  end

  def with_status(query, statuses) when is_list(statuses) do
    from [external_checklist: ec] in query, where: ec.status in ^statuses
  end

  def with_status(query, status) do
    from [external_checklist: ec] in query, where: ec.status == ^status
  end

  def with_location(query) do
    from [external_checklist: ec] in query, where: not is_nil(ec.location_id)
  end

  def without_location(query) do
    from [external_checklist: ec] in query, where: is_nil(ec.location_id)
  end

  def excluding_external_ids(query, external_ids) do
    from [external_checklist: ec] in query, where: ec.external_id not in ^external_ids
  end

  def select_all(query) do
    from [external_checklist: ec] in query, select: ec
  end

  def newest_first(query) do
    from [external_checklist: ec] in query, order_by: [desc: ec.id]
  end
end
