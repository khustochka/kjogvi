defmodule Kjogvi.Birding.Lifelist.FilterTest do
  use ExUnit.Case, async: true

  alias Kjogvi.Birding.Lifelist.Filter

  describe "all_observations?/1" do
    test "holds for options that only change the presentation" do
      assert Filter.all_observations?(Filter.discombo!([]))
      assert Filter.all_observations?(Filter.discombo!(sort: :taxonomy, species_only: true))
    end

    test "does not hold for any option that leaves observations out" do
      for option <- [
            year: 2024,
            month: 5,
            location: %Kjogvi.Geo.Location{},
            motorless: true,
            exclude_heard_only: true
          ] do
        refute Filter.all_observations?(Filter.discombo!([option])), inspect(option)
      end
    end
  end
end
