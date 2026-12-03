defmodule Kjogvi.Birdnik.ChecklistConverterTest do
  use ExUnit.Case, async: true

  alias Kjogvi.Birdnik.ChecklistConverter

  @data %{
    "observ_date" => "2026-09-19",
    "start_time" => "07:05",
    "protocol" => "Traveling",
    "duration_minutes" => 95,
    "distance_kms" => 3.2,
    "area_acres" => nil,
    "observers" => 2,
    "notes" => "Checklist comments",
    "complete" => true,
    "observations" => [
      %{
        "name" => "Mallard",
        "species_code" => "mallar3",
        "count" => "12",
        "comments" => "",
        "obs_id" => "OBS1"
      }
    ]
  }

  defp convert(overrides \\ %{}),
    do: ChecklistConverter.checklist_attrs("S1", Map.merge(@data, overrides))

  defp observation(overrides) do
    %{"observations" => [Map.merge(hd(@data["observations"]), overrides)]}
    |> convert()
    |> Map.fetch!(:observations)
    |> hd()
  end

  test "converts checklist fields" do
    attrs = convert()

    assert attrs.ebird_id == "S1"
    assert attrs.observ_date == "2026-09-19"
    assert attrs.start_time == ~T[07:05:00]
    assert attrs.effort_type == "TRAVEL"
    assert attrs.effort_name == nil
    assert attrs.duration_minutes == 95
    assert attrs.distance_kms == 3.2
    assert attrs.observers == "2"
    assert attrs.ebird_complete == true
    assert attrs.notes == "Checklist comments"
    assert attrs.motorless == false
    assert attrs.import_source == :ebird

    assert [
             %{
               taxon: %{name: "Mallard", code: "mallar3"},
               quantity: "12",
               voice: false,
               notes: nil,
               ebird_obs_id: "OBS1",
               import_source: :ebird
             }
           ] = attrs.observations
  end

  test "maps an unknown protocol to OTHER keeping its name" do
    assert %{effort_type: "OTHER", effort_name: "Nocturnal Flight Call Count"} =
             convert(%{"protocol" => "Nocturnal Flight Call Count"})
  end

  test "leaves a missing start time and solo party blank" do
    assert %{start_time: nil, observers: nil} = convert(%{"start_time" => nil, "observers" => 1})
  end

  test "treats notes starting with ML as motorless" do
    assert %{motorless: true, notes: nil} = convert(%{"notes" => "ML"})
    assert %{motorless: true, notes: "ML\nBy bike"} = convert(%{"notes" => "ML\nBy bike"})
    assert %{motorless: true} = convert(%{"notes" => "ML, by bike"})
  end

  test "does not treat ML elsewhere in the notes as motorless" do
    assert %{motorless: false} = convert(%{"notes" => "MLK Park"})
    assert %{motorless: false} = convert(%{"notes" => "By car\nML"})
    assert %{motorless: false} = convert(%{"notes" => "ml"})
  end

  test "marks voice observations and strips the V marker" do
    assert %{voice: true, notes: nil} = observation(%{"comments" => "V"})
    assert %{voice: true, notes: "Heard only"} = observation(%{"comments" => "Heard only"})
    assert %{voice: false, notes: "Very close"} = observation(%{"comments" => "Very close"})
  end

  test "keeps an uncounted X verbatim" do
    assert %{quantity: "X"} = observation(%{"count" => "X"})
  end
end
