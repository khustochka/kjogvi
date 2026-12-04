defmodule Kjogvi.Birdnik.ExternalChecklist do
  @moduledoc """
  An external checklist preloaded from Birdnik, awaiting review and import as a
  `Kjogvi.Birding.Checklist`.

  The preload fields (`time`, `location_name`, `county`, `state_prov`, `country`) are
  display text as shown on eBird, not parsed. The user picks the `location` the
  checklist is imported at; `status` tracks the import:
  `pending → requested → imported | failed`. An imported one links its
  `checklist`, and is deleted along with it. `suggested_parent_id` is the parent
  offered for a new location after the preloaded one.
  """

  use Kjogvi.Schema

  import Ecto.Changeset

  @preload_fields [:external_id, :time, :location_name, :county, :state_prov, :country, :url]

  @preload_types Map.new(@preload_fields, &{&1, :string})

  # eBird names a location picked on the map by its coordinates, e.g. "Rossmere (49.9301, -97.0951)".
  @coords_regex ~r/[\s,]*\(?\s*(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)\s*\)?/

  def preload_fields, do: @preload_fields

  schema "external_checklists" do
    field :external_id, :string
    field :time, :string
    field :location_name, :string
    field :county, :string
    field :state_prov, :string
    field :country, :string
    field :url, :string

    field :status, Ecto.Enum,
      values: [:pending, :requested, :imported, :failed],
      default: :pending

    field :error, :string
    field :suggested_parent_id, :integer, virtual: true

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
  Query params presetting a new location after the preloaded one: its name and
  slug, the coordinates found in the name, taken out of it, and the suggested
  parent.
  """
  def new_location_params(%__MODULE__{location_name: location_name} = external_checklist) do
    name = @coords_regex |> Regex.replace(location_name, "") |> String.trim()

    coords =
      case Regex.run(@coords_regex, location_name, capture: :all_but_first) do
        [lat, lon] -> [lat: lat, lon: lon]
        nil -> []
      end

    Enum.reject(
      [name_en: name, slug: Kjogvi.Util.String.slugify(name)] ++
        coords ++ [parent_id: external_checklist.suggested_parent_id],
      &(elem(&1, 1) in [nil, ""])
    )
  end

  @doc """
  The Birdnik-provided link, falling back to the eBird checklist page.
  """
  def link_url(%__MODULE__{url: url}) when is_binary(url) and url != "", do: url

  def link_url(%__MODULE__{external_id: external_id}),
    do: "https://ebird.org/checklist/#{external_id}"
end
