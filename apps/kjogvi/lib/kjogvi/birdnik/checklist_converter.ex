defmodule Kjogvi.Birdnik.ChecklistConverter do
  @moduledoc """
  Pure conversion of a checklist fetched by Birdnik (see `docs/birdnik.md` in
  Birdnik) into `Kjogvi.Birding.Checklist.import_changeset/2` attrs, and of its
  eBird location into `Kjogvi.Ebird.UserLocation` attrs.

  Values arrive as shown on the eBird checklist page; data of an unexpected
  shape raises, for the caller to handle. Taxa are not resolved
  here: each observation keeps its eBird `name` and `species_code` under
  `:taxon` for the caller to turn into a `taxon_key`.

  Conventions carried over from Quails:

    * an observation commented "V", "heard" or "Heard only…" is marked `voice`,
      and a comment of just "V" is dropped from its notes. With
      `record_heard_only: false`, such comments are kept as they are;
    * checklist notes starting with the word "ML" mark the checklist
      `motorless`, and notes consisting of just "ML" are dropped. With
      `record_motorless: false`, such notes are kept as they are.
  """

  @effort_by_protocol %{
    "Traveling" => "TRAVEL",
    "Stationary" => "STATIONARY",
    "Incidental" => "INCIDENTAL",
    "Area" => "AREA",
    "Historical" => "HISTORICAL"
  }

  @doc """
  The eBird location id and coordinates; `nil` when Birdnik sends no id.
  """
  def user_location_attrs(data) do
    case data["loc_id"] do
      nil -> nil
      "L" <> _ = loc_id -> %{ebird_loc_id: loc_id, lat: data["lat"], lon: data["lon"]}
    end
  end

  def checklist_attrs(external_id, data, opts \\ []) do
    {motorless, notes} =
      data["notes"]
      |> blank_to_nil()
      |> motorless_and_notes(Keyword.get(opts, :record_motorless, true))

    {effort_type, effort_name} = effort(data["protocol"])
    record_heard_only = Keyword.get(opts, :record_heard_only, true)

    %{
      ebird_id: external_id,
      observ_date: data["observ_date"],
      start_time: parse_time(data["start_time"]),
      effort_type: effort_type,
      effort_name: effort_name,
      duration_minutes: data["duration_minutes"],
      distance_kms: data["distance_kms"],
      area_acres: data["area_acres"],
      observers: observers(data["observers"]),
      ebird_complete: data["complete"],
      notes: notes,
      motorless: motorless,
      import_source: :ebird,
      observations:
        Enum.map(data["observations"] || [], &observation_attrs(&1, record_heard_only))
    }
  end

  defp motorless_and_notes(notes, false), do: {false, notes}
  defp motorless_and_notes(nil, true), do: {false, nil}
  defp motorless_and_notes("ML", true), do: {true, nil}
  defp motorless_and_notes(notes, true), do: {Regex.match?(~r/\AML\b/, notes), notes}

  defp observation_attrs(obs, record_heard_only) do
    notes = blank_to_nil(obs["comments"])
    voice = record_heard_only and voice?(notes)

    %{
      taxon: %{name: String.trim(obs["name"] || ""), code: obs["species_code"]},
      quantity: blank_to_nil(obs["count"]),
      voice: voice,
      notes: if(voice, do: strip_voice_marker(notes), else: notes),
      ebird_obs_id: obs["obs_id"],
      import_source: :ebird
    }
  end

  defp voice?(nil), do: false

  defp voice?(notes) do
    downcased = String.downcase(notes)
    downcased in ["v", "heard"] or String.starts_with?(downcased, "heard only")
  end

  defp strip_voice_marker(notes) do
    notes |> String.replace(~r/^\s*V\s*$\n*/im, "") |> blank_to_nil()
  end

  # An unrecognized protocol becomes OTHER, keeping its name.
  defp effort(nil), do: {nil, nil}

  defp effort(protocol) do
    case Map.fetch(@effort_by_protocol, protocol) do
      {:ok, effort_type} -> {effort_type, nil}
      :error -> {"OTHER", protocol}
    end
  end

  # eBird gives the party size; a solo checklist (1 or unset) leaves it blank.
  defp observers(count) when is_integer(count) and count > 1, do: Integer.to_string(count)
  defp observers(_), do: nil

  defp parse_time(nil), do: nil
  defp parse_time(hh_mm), do: Time.from_iso8601!(hh_mm <> ":00")

  defp blank_to_nil(nil), do: nil

  defp blank_to_nil(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
