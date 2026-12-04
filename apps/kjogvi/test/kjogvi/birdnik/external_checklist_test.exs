defmodule Kjogvi.Birdnik.ExternalChecklistTest do
  use ExUnit.Case, async: true

  alias Kjogvi.Birdnik.ExternalChecklist

  describe "new_location_params/1" do
    test "presets the name and its slug" do
      assert ExternalChecklist.new_location_params(%ExternalChecklist{
               location_name: "Winnipeg--Kildonan Park"
             }) == [name_en: "Winnipeg--Kildonan Park", slug: "winnipeg-kildonan-park"]
    end

    test "takes coordinates out of the name" do
      assert ExternalChecklist.new_location_params(%ExternalChecklist{
               location_name: "Rossmere (49.9301, -97.0951)"
             }) == [name_en: "Rossmere", slug: "rossmere", lat: "49.9301", lon: "-97.0951"]
    end

    test "presets the suggested parent" do
      assert ExternalChecklist.new_location_params(%ExternalChecklist{
               location_name: "Rossmere",
               suggested_parent_id: 7
             }) == [name_en: "Rossmere", slug: "rossmere", parent_id: 7]
    end

    test "leaves out the name of a location named only by coordinates" do
      assert ExternalChecklist.new_location_params(%ExternalChecklist{
               location_name: "49.9301,-97.0951"
             }) == [lat: "49.9301", lon: "-97.0951"]
    end
  end
end
