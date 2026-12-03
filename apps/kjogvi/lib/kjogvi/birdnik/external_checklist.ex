defmodule Kjogvi.Birdnik.ExternalChecklist do
  @moduledoc """
  An external checklist preloaded from Birdnik, awaiting review and import as a
  `Kjogvi.Birding.Checklist`.

  The preload fields (`time`, `location_name`, `county`, `state_prov`) are
  display text as shown on eBird, not parsed. The user picks the `location` the
  checklist is imported at; `status` tracks the import:
  `pending → requested → imported | failed`. An imported one links its
  `checklist`, and is deleted along with it.
  """

  use Kjogvi.Schema

  import Ecto.Changeset

  @preload_fields [:external_id, :time, :location_name, :county, :state_prov, :url]

  @preload_types Map.new(@preload_fields, &{&1, :string})

  def preload_fields, do: @preload_fields

  schema "external_checklists" do
    field :external_id, :string
    field :time, :string
    field :location_name, :string
    field :county, :string
    field :state_prov, :string
    field :url, :string

    field :status, Ecto.Enum,
      values: [:pending, :requested, :imported, :failed],
      default: :pending

    field :error, :string

    belongs_to :user, Kjogvi.Accounts.User
    belongs_to :location, Kjogvi.Geo.Location
    belongs_to :checklist, Kjogvi.Birding.Checklist

    timestamps()
  end

  def location_changeset(external_checklist, attrs) do
    external_checklist
    |> cast(attrs, [:location_id])
    |> foreign_key_constraint(:location_id)
  end

  @doc """
  Validates a preload row pushed by Birdnik into insertable preload fields;
  its `"location"` is the `location_name`.
  """
  def preload_attrs(row) when is_map(row) do
    params = Map.put(row, "location_name", row["location"])

    {Map.new(@preload_fields, &{&1, nil}), @preload_types}
    |> cast(params, @preload_fields)
    |> validate_required(:external_id)
    |> apply_action(:insert)
  end

  def preload_attrs(row), do: {:error, "not an object: #{inspect(row)}"}

  @doc """
  The Birdnik-provided link, falling back to the eBird checklist page.
  """
  def link_url(%__MODULE__{url: url}) when is_binary(url) and url != "", do: url

  def link_url(%__MODULE__{external_id: external_id}),
    do: "https://ebird.org/checklist/#{external_id}"
end
