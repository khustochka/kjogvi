defmodule KjogviWeb.Live.Lifelist.IndexTest do
  alias Kjogvi.Factory
  use KjogviWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  setup do
    %{user: Kjogvi.AccountsFixtures.user_fixture()}
  end

  def get_number_of_species(html) do
    {:ok, doc} = Floki.parse_document(html)

    Floki.find(doc, "#lifelist-table li[id^=lifer-]")
    |> length()
  end

  test "renders with no observations", %{conn: conn, user: user} do
    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 0
  end

  test "renders with species observation", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user)
    )

    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 1
  end

  test "links to the species page, which is not a LiveView, with a regular link", %{
    conn: conn,
    user: user
  } do
    {taxon, species} = Factory.create_species_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user)
    )

    {:ok, lv, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert has_element?(
             lv,
             "#lifelist-table a[href='#{~p"/species/#{species}"}']:not([data-phx-link])"
           )
  end

  test "offers only the years with observations in the filtered month", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    for date <- [~D[2021-05-10], ~D[2022-06-10], ~D[2023-05-10]] do
      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(taxon),
        checklist: insert(:checklist, user: user, observ_date: date)
      )
    end

    {:ok, lv, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist?month=5")

    assert has_element?(lv, "#lifelist-year-selector a", "2021")
    assert has_element?(lv, "#lifelist-year-selector a", "2023")
    assert has_element?(lv, "#lifelist-year-selector span", "2022")
    refute has_element?(lv, "#lifelist-year-selector a", "2022")
  end

  describe "excluding heard only" do
    test "counts heard-only species separately", %{conn: conn, user: user} do
      {seen, _} = Factory.create_species_taxon_with_page()
      {heard, _} = Factory.create_species_taxon_with_page()
      checklist = insert(:checklist, user: user)
      insert(:observation, taxon_key: Ornitho.Schema.Taxon.key(seen), checklist: checklist)

      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(heard),
        checklist: checklist,
        voice: true
      )

      {:ok, lv, _html} =
        live(conn, ~p"/users/#{user.nickname}/lifelist?exclude_heard_only=true")

      assert has_element?(lv, "#lifelist-total", "1")
      assert has_element?(lv, "#lifelist-total", "species seen")
      assert has_element?(lv, "a#lifelist-heard-only-total[href='#heard-only-list']", "1")
    end

    test "notes when there are no heard-only species", %{conn: conn, user: user} do
      {seen, _} = Factory.create_species_taxon_with_page()

      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(seen),
        checklist: insert(:checklist, user: user)
      )

      {:ok, lv, _html} =
        live(conn, ~p"/users/#{user.nickname}/lifelist?exclude_heard_only=true")

      assert has_element?(lv, "#lifelist-heard-only-total", "No heard only species")
      refute has_element?(lv, "a#lifelist-heard-only-total")
    end
  end

  test "public lifelist hides a private ancestor's name in the location column",
       %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    country = insert(:country, name_en: "Canada")

    # A private subdivision1 between the public country and a public city.
    secret =
      insert(:location,
        name_en: "SecretRegion",
        location_type: "subdivision1",
        is_private: true,
        country: country
      )

    city =
      insert(:location,
        name_en: "Winnipeg",
        location_type: "city",
        country: country,
        subdivision1_id: secret.id
      )

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user, location: city)
    )

    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert html =~ "Winnipeg"
    assert html =~ "Canada"
    refute html =~ "SecretRegion"
  end

  test "renders with spuh observation", %{conn: conn, user: user} do
    taxon = Ornitho.Factory.insert(:taxon, category: "spuh")

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user)
    )

    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 0
  end

  test "renders with subspecies observation", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_subspecies_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user)
    )

    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 1
  end

  test "filters by year", %{conn: conn, user: user} do
    {species1, _} = Factory.create_species_taxon_with_page()
    {species2, _} = Factory.create_species_taxon_with_page()

    checklist1 = insert(:checklist, user: user, observ_date: ~D[2023-06-07])
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(species1))
    checklist2 = insert(:checklist, user: user, observ_date: ~D[2022-04-03])
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(species2))

    {:ok, _index_live, html} = live(conn, ~p"/users/#{user.nickname}/lifelist/2022")

    assert html =~ species2.name_en
    assert not (html =~ species1.name_en)
  end

  test "empty year lifelist returns Not Found, but still renders", %{conn: conn, user: user} do
    conn = get(conn, "/users/#{user.nickname}/lifelist/2022")
    resp = html_response(conn, 404)

    assert get_number_of_species(resp) == 0
  end

  test "empty unfiltered lifelist does not return Not Found status", %{conn: conn, user: user} do
    conn = get(conn, "/users/#{user.nickname}/lifelist")
    resp = html_response(conn, 200)

    assert get_number_of_species(resp) == 0
  end

  test "non-empty year lifelist responds OK", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(taxon),
      checklist: insert(:checklist, user: user, observ_date: ~D[2022-04-03])
    )

    conn = get(conn, "/users/#{user.nickname}/lifelist/2022")
    resp = html_response(conn, 200)

    assert get_number_of_species(resp) == 1
  end

  test "empty location lifelist returns Not Found", %{conn: conn, user: user} do
    insert(:country, slug: "canada", name_en: "Canada")

    conn = get(conn, "/users/#{user.nickname}/lifelist/canada")
    html_response(conn, 404)
  end

  test "non-empty year list is indexed by robots", %{conn: conn, user: user} do
    {species, _} = Factory.create_species_taxon_with_page()

    insert(:observation,
      taxon_key: Ornitho.Schema.Taxon.key(species),
      checklist: insert(:checklist, user: user, observ_date: ~D[2023-06-07])
    )

    conn = get(conn, "/users/#{user.nickname}/lifelist/2023")
    resp = html_response(conn, 200)

    {:ok, html} = Floki.parse_document(resp)

    assert html |> Floki.find("meta[name=robots]") |> Enum.empty?()
  end

  test "empty year list is not indexed by robots", %{conn: conn, user: user} do
    conn = get(conn, "/users/#{user.nickname}/lifelist/2022")
    resp = html_response(conn, 404)

    {:ok, html} = Floki.parse_document(resp)

    assert Floki.attribute(html, "meta[name=robots]", "content") == ["noindex"]
  end

  test "lifelist filtered by location", %{conn: conn, user: user} do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    usa =
      insert(:country,
        slug: "usa",
        name_en: "United States"
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    {taxon1, _} = Factory.create_species_taxon_with_page()
    checklist1 = insert(:checklist, user: user, location: brovary)
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    {taxon2, _} = Factory.create_species_taxon_with_page()
    checklist2 = insert(:checklist, user: user, location: usa)
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    conn = get(conn, "/users/#{user.nickname}/lifelist/ukraine")
    resp = html_response(conn, 200)

    assert get_number_of_species(resp) == 1
  end

  test "filtered-by-location list omits the filter location from each row's name",
       %{conn: conn, user: user} do
    ukraine = insert(:country, slug: "ukraine", name_en: "Ukraine")

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: brovary)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, _view, html} = live(conn, "/users/#{user.nickname}/lifelist/ukraine")

    {:ok, doc} = Floki.parse_document(html)

    row_name =
      Floki.find(doc, "#lifelist-table li[id^=lifer-]")
      |> Floki.text()

    assert row_name =~ "Brovary"
    refute row_name =~ "Ukraine"
  end

  test "shows linked ancestor segments as a subheader when filtered below country",
       %{conn: conn, user: user} do
    ukraine = insert(:country, slug: "ukraine", name_en: "Ukraine")

    kyiv_obl =
      insert(:location,
        slug: "kyiv-oblast",
        name_en: "Kyiv Oblast",
        location_type: "subdivision1",
        country: ukraine
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine,
        subdivision1_id: kyiv_obl.id
      )

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: brovary)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, "/users/#{user.nickname}/lifelist/brovary")

    subheader = view |> element("#lifelist-location-subheader") |> render()
    # The location's own name is in the title, not repeated in the subheader.
    refute subheader =~ "Brovary"
    # Ancestor segments are comma-separated.
    assert subheader =~ "Kyiv Oblast"
    assert subheader =~ ","

    # Each ancestor segment links to its own lifelist.
    assert view
           |> element(
             "#lifelist-location-subheader a[href='/users/#{user.nickname}/lifelist/ukraine']",
             "Ukraine"
           )
           |> has_element?()

    assert view
           |> element(
             "#lifelist-location-subheader a[href='/users/#{user.nickname}/lifelist/kyiv-oblast']",
             "Kyiv Oblast"
           )
           |> has_element?()
  end

  test "omits the subheader for the unfiltered (World) list", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    insert(:observation,
      checklist: insert(:checklist, user: user),
      taxon_key: Ornitho.Schema.Taxon.key(taxon)
    )

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    refute has_element?(view, "#lifelist-location-subheader")
  end

  test "omits the subheader for a country list", %{conn: conn, user: user} do
    ukraine = insert(:country, slug: "ukraine", name_en: "Ukraine")

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: ukraine)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, "/users/#{user.nickname}/lifelist/ukraine")

    refute has_element?(view, "#lifelist-location-subheader")
  end

  test "subheader drops a private ancestor on a public list", %{conn: conn, user: user} do
    country = insert(:country, name_en: "Canada")

    secret =
      insert(:location,
        name_en: "SecretRegion",
        location_type: "subdivision1",
        is_private: true,
        country: country
      )

    city =
      insert(:location,
        slug: "winnipeg",
        name_en: "Winnipeg",
        location_type: "city",
        country: country,
        subdivision1_id: secret.id
      )

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: city)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, "/users/#{user.nickname}/lifelist/winnipeg")

    subheader = view |> element("#lifelist-location-subheader") |> render()
    assert subheader =~ "Canada"
    refute subheader =~ "Winnipeg"
    refute subheader =~ "SecretRegion"
  end

  test "toggling Motorless only in-session narrows the list to motorless checklists",
       %{conn: conn, user: user} do
    {motorless_taxon, _} = Factory.create_species_taxon_with_page()
    {motorized_taxon, _} = Factory.create_species_taxon_with_page()

    motorless_checklist = insert(:checklist, user: user, motorless: true)

    insert(:observation,
      checklist: motorless_checklist,
      taxon_key: Ornitho.Schema.Taxon.key(motorless_taxon)
    )

    motorized_checklist = insert(:checklist, user: user, motorless: false)

    insert(:observation,
      checklist: motorized_checklist,
      taxon_key: Ornitho.Schema.Taxon.key(motorized_taxon)
    )

    {:ok, view, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 2

    html =
      view
      |> element("a[role=switch][aria-label='Motorless only']")
      |> render_click()

    assert get_number_of_species(html) == 1
    assert html =~ motorless_taxon.name_en
    refute html =~ motorized_taxon.name_en
  end

  test "toggling Motorless only in-session empties the list when no motorless checklists exist",
       %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()

    checklist = insert(:checklist, user: user, motorless: false)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    assert get_number_of_species(html) == 1

    html =
      view
      |> element("a[role=switch][aria-label='Motorless only']")
      |> render_click()

    assert get_number_of_species(html) == 0
    refute html =~ taxon.name_en
  end

  test "lifelist filtered by year and location", %{conn: conn, user: user} do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    usa =
      insert(:country,
        slug: "usa",
        name_en: "United States"
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    {taxon1, _} = Factory.create_species_taxon_with_page()
    checklist1 = insert(:checklist, user: user, observ_date: ~D"2022-11-18", location: brovary)
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    {taxon2, _} = Factory.create_species_taxon_with_page()
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-07-16", location: brovary)
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))
    {taxon3, _} = Factory.create_species_taxon_with_page()
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2022-07-16", location: usa)
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon3))

    conn = get(conn, "/users/#{user.nickname}/lifelist/2022/ukraine")
    resp = html_response(conn, 200)

    assert get_number_of_species(resp) == 1
  end

  test "location checklist shows breadcrumb with ancestors when filtered", %{
    conn: conn,
    user: user
  } do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    oblast =
      insert(:location,
        slug: "kyiv-oblast",
        name_en: "Kyiv Oblast",
        location_type: "subdivision1",
        country: ukraine
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine,
        subdivision1_id: oblast.id
      )

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: brovary)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist/kyiv-oblast")

    assert has_element?(view, "#lifelist-location-selector")
    # Breadcrumb shows World and Ukraine (the country ancestor) as links
    assert has_element?(view, "#lifelist-location-selector a", "World")
    assert has_element?(view, "#lifelist-location-selector a", "Ukraine")
    # Kyiv Oblast is the selected pill in the siblings list
    assert has_element?(view, "#lifelist-location-selector span.font-bold", "Kyiv Oblast")
  end

  test "location checklist shows World as bold when no location filter", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert has_element?(view, "#lifelist-location-selector span.font-bold", "World")
  end

  test "location selector only lists locations with observations", %{conn: conn, user: user} do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    # A country with no observations at all — must not appear.
    insert(:country,
      slug: "usa",
      name_en: "United States"
    )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, location: brovary)
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert has_element?(view, "#lifelist-location-selector a", "Ukraine")
    refute has_element?(view, "#lifelist-location-selector a", "United States")
  end

  test "location pill is present but inactive when outside the current filter", %{
    conn: conn,
    user: user
  } do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    usa =
      insert(:country,
        slug: "usa",
        name_en: "United States"
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    # Ukraine has a 2022 observation; USA only has a 2023 one.
    {taxon1, _} = Factory.create_species_taxon_with_page()
    checklist1 = insert(:checklist, user: user, observ_date: ~D"2022-05-01", location: brovary)
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    {taxon2, _} = Factory.create_species_taxon_with_page()
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-05-01", location: usa)
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    # Filtering by 2022: USA still renders (has observations overall) but is
    # inactive, so it shows as a non-link span rather than a clickable link.
    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist/2022")

    assert has_element?(view, "#lifelist-location-selector a", "Ukraine")
    refute has_element?(view, "#lifelist-location-selector a", "United States")
    assert has_element?(view, "#lifelist-location-selector span", "United States")
  end

  test "lifelist with valid year and invalid location", %{conn: conn, user: user} do
    assert_error_sent :not_found, fn ->
      get(conn, "/users/#{user.nickname}/lifelist/2022/testtest")
    end
  end

  test "each row has an anchor id matching its rank", %{conn: conn, user: user} do
    {taxon1, _} = Factory.create_species_taxon_with_page()
    {taxon2, _} = Factory.create_species_taxon_with_page()

    checklist1 = insert(:checklist, user: user, observ_date: ~D"2023-01-01")
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-06-01")
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    # 2 species total; most recent is rank 2, oldest is rank 1
    assert has_element?(view, "#lifer-2")
    assert has_element?(view, "#lifer-1")
  end

  test "sorting taxonomically reorders species", %{conn: conn, user: user} do
    {taxon1, _} = Factory.create_species_taxon_with_page()
    {taxon2, _} = Factory.create_species_taxon_with_page()

    # taxon1 created first ⇒ lower sort_order; observed earlier
    checklist1 = insert(:checklist, user: user, observ_date: ~D"2020-01-01")
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2024-01-01")
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    pos = fn html, taxon ->
      :binary.match(html, taxon.name_en) |> elem(0)
    end

    {:ok, _view, taxonomy_html} =
      live(conn, ~p"/users/#{user.nickname}/lifelist?sort=taxonomy")

    # Taxonomic (sort_order asc): taxon1 first
    assert pos.(taxonomy_html, taxon1) < pos.(taxonomy_html, taxon2)

    {:ok, _view, date_html} = live(conn, ~p"/users/#{user.nickname}/lifelist")
    # Date desc: taxon2 (more recent) first
    assert pos.(date_html, taxon2) < pos.(date_html, taxon1)
  end

  test "date sort groups lifers by year of first encounter", %{conn: conn, user: user} do
    {taxon1, _} = Factory.create_species_taxon_with_page()
    {taxon2, _} = Factory.create_species_taxon_with_page()
    {taxon3, _} = Factory.create_species_taxon_with_page()

    checklist1 = insert(:checklist, user: user, observ_date: ~D"2021-05-01")
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-04-01")
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))
    checklist3 = insert(:checklist, user: user, observ_date: ~D"2023-09-01")
    insert(:observation, checklist: checklist3, taxon_key: Ornitho.Schema.Taxon.key(taxon3))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert has_element?(view, "#first-record-2023")
    assert has_element?(view, "#first-record-2021")
    assert has_element?(view, "#lifelist-table h3", "First recorded in")
  end

  test "year header is omitted when filtered by year", %{conn: conn, user: user} do
    {taxon, _} = Factory.create_species_taxon_with_page()
    checklist = insert(:checklist, user: user, observ_date: ~D"2023-05-01")
    insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist/2023")

    refute has_element?(view, "#first-record-2023")
    refute has_element?(view, "#lifelist-table h3", "First recorded in")
  end

  test "year header is omitted when sorting taxonomically", %{conn: conn, user: user} do
    {taxon1, _} = Factory.create_species_taxon_with_page()
    {taxon2, _} = Factory.create_species_taxon_with_page()

    checklist1 = insert(:checklist, user: user, observ_date: ~D"2021-05-01")
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-04-01")
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist?sort=taxonomy")

    refute has_element?(view, "#first-record-2023")
    refute has_element?(view, "#lifelist-table h3", "First recorded in")
  end

  test "sort selector links toggle between date and taxonomy", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

    assert has_element?(view, "ul[aria-label=Sort] a", "Taxonomic")
    assert has_element?(view, "ul[aria-label=Sort] span", "By date")

    {:ok, view2, _html2} = live(conn, ~p"/users/#{user.nickname}/lifelist?sort=taxonomy")

    assert has_element?(view2, "ul[aria-label=Sort] span", "Taxonomic")
    assert has_element?(view2, "ul[aria-label=Sort] a", "By date")
  end

  test "correct links for guest user", %{conn: conn, user: user} do
    ukraine =
      insert(:country,
        slug: "ukraine",
        name_en: "Ukraine"
      )

    brovary =
      insert(:location,
        slug: "brovary",
        name_en: "Brovary",
        location_type: "city",
        country: ukraine
      )

    {taxon1, _} = Factory.create_species_taxon_with_page()
    checklist1 = insert(:checklist, user: user, observ_date: ~D"2022-11-18", location: brovary)
    insert(:observation, checklist: checklist1, taxon_key: Ornitho.Schema.Taxon.key(taxon1))
    {taxon2, _} = Factory.create_species_taxon_with_page()
    checklist2 = insert(:checklist, user: user, observ_date: ~D"2023-07-16", location: brovary)
    insert(:observation, checklist: checklist2, taxon_key: Ornitho.Schema.Taxon.key(taxon2))

    conn = get(conn, "/users/#{user.nickname}/lifelist")
    resp = html_response(conn, 200)

    {:ok, doc} = Floki.parse_document(resp)
    links = Floki.find(doc, "li a") |> Enum.flat_map(&Floki.attribute(&1, "href"))

    assert ~p"/users/#{user.nickname}/lifelist/2022" in links
    assert ~p"/users/#{user.nickname}/lifelist/2023" in links
  end

  describe "community lifelist" do
    test "aggregates species across all users", %{conn: conn, user: user} do
      other_user = Kjogvi.AccountsFixtures.user_fixture()

      {taxon1, _} = Factory.create_species_taxon_with_page()
      {taxon2, _} = Factory.create_species_taxon_with_page()

      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(taxon1),
        checklist: insert(:checklist, user: user)
      )

      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(taxon2),
        checklist: insert(:checklist, user: other_user)
      )

      {:ok, _index_live, html} = live(conn, ~p"/community/lifelist")

      assert get_number_of_species(html) == 2
      assert html =~ taxon1.name_en
      assert html =~ taxon2.name_en
    end

    test "empty year lifelist returns Not Found, but still renders", %{conn: conn} do
      conn = get(conn, "/community/lifelist/2022")
      resp = html_response(conn, 404)

      assert get_number_of_species(resp) == 0
    end

    test "filter links point back to the community URL space", %{conn: conn, user: user} do
      insert(:observation,
        taxon_key: Ornitho.Schema.Taxon.key(elem(Factory.create_species_taxon_with_page(), 0)),
        checklist: insert(:checklist, user: user, observ_date: ~D"2023-07-16")
      )

      conn = get(conn, ~p"/community/lifelist")
      resp = html_response(conn, 200)

      {:ok, doc} = Floki.parse_document(resp)
      links = Floki.find(doc, "li a") |> Enum.flat_map(&Floki.attribute(&1, "href"))

      assert ~p"/community/lifelist/2023" in links
    end
  end

  describe "when the user doesn't record motorless" do
    setup %{user: user} do
      insert(:user_preferences, user: user, record_motorless: false)

      {taxon, _} = Factory.create_species_taxon_with_page()
      checklist = insert(:checklist, user: user, motorless: false)
      insert(:observation, checklist: checklist, taxon_key: Ornitho.Schema.Taxon.key(taxon))
      :ok
    end

    test "their lifelist has no motorless filter and ignores the param", %{conn: conn, user: user} do
      {:ok, view, html} = live(conn, ~p"/users/#{user.nickname}/lifelist?motorless=true")

      refute has_element?(view, "a[role=switch][aria-label='Motorless only']")
      assert get_number_of_species(html) == 1
    end

    test "the community lifelist keeps the filter", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/community/lifelist")

      assert has_element?(view, "a[role=switch][aria-label='Motorless only']")
    end
  end

  describe "when the user doesn't record heard only" do
    setup %{user: user} do
      {taxon, _} = Factory.create_species_taxon_with_page()

      insert(:observation,
        checklist: insert(:checklist, user: user),
        taxon_key: Ornitho.Schema.Taxon.key(taxon),
        voice: true
      )

      :ok
    end

    test "their lifelist has no heard-only filter and ignores the param", %{
      conn: conn,
      user: user
    } do
      insert(:user_preferences, user: user, record_heard_only: false)

      {:ok, view, html} = live(conn, ~p"/users/#{user.nickname}/lifelist?exclude_heard_only=true")

      refute has_element?(view, "a[role=switch][aria-label='Exclude heard only']")
      assert has_element?(view, "a[role=switch][aria-label='Motorless only']")
      assert get_number_of_species(html) == 1
    end

    test "the community lifelist never has the filter and ignores the param", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/community/lifelist?exclude_heard_only=true")

      refute has_element?(view, "a[role=switch][aria-label='Exclude heard only']")
      refute has_element?(view, "#lifelist-heard-only-total")
      assert has_element?(view, "a[role=switch][aria-label='Motorless only']")
      assert get_number_of_species(html) == 1
    end

    test "no toggles are left when motorless isn't recorded either", %{conn: conn, user: user} do
      insert(:user_preferences, user: user, record_heard_only: false, record_motorless: false)

      {:ok, view, _html} = live(conn, ~p"/users/#{user.nickname}/lifelist")

      refute has_element?(view, "#lifelist-toggles")
    end
  end
end
