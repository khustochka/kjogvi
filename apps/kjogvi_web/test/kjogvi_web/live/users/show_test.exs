defmodule KjogviWeb.Live.Users.ShowTest do
  use KjogviWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Kjogvi.Factory

  setup do
    %{user: Kjogvi.AccountsFixtures.user_fixture()}
  end

  test "shows the year list for the latest year with observations", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    for date <- [~D[2021-05-10], ~D[2023-05-10]] do
      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(taxon),
        checklist: insert(:checklist, user: user, observ_date: date)
      )
    end

    # Another user's later observation does not affect the year
    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, observ_date: ~D[2024-05-10])
    )

    {:ok, lv, _html} = live(conn, ~p"/users/#{user.nickname}")

    assert has_element?(lv, "h2", "2023 Year List")
    refute has_element?(lv, "h2", "2021 Year List")
    refute has_element?(lv, "h2", "2024 Year List")
  end

  test "shows no year list without observations", %{conn: conn, user: user} do
    {:ok, lv, _html} = live(conn, ~p"/users/#{user.nickname}")

    assert has_element?(lv, "h2", "Last 5 lifers")
    refute has_element?(lv, "h2", "Year List")
  end
end
