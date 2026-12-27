defmodule Kjogvi.BirdnikTest do
  use Kjogvi.DataCase, async: true

  import Kjogvi.Factory

  alias Kjogvi.Birding.Checklist
  alias Kjogvi.Birdnik

  defp preload_row(external_id, overrides \\ %{}) do
    Map.merge(
      %{
        "external_id" => external_id,
        "time" => "23 Sep 2026 7:15 AM",
        "location" => "Brovary",
        "county" => "Brovarskyi",
        "state_prov" => "Kyiv Oblast",
        "country" => "Ukraine",
        "url" => "https://ebird.org/checklist/#{external_id}"
      },
      overrides
    )
  end

  defp link_birdnik(user) do
    {:ok, _} =
      Kjogvi.ExternalAccounts.save_external_account(user, :birdnik, %{
        "username" => "birder",
        "credentials" => %{"password" => "secret"}
      })

    user
  end

  defp user_with_book do
    book = Ornitho.Factory.insert(:book)

    mallard =
      Ornitho.Factory.insert(:taxon, book: book, name_en: "Mallard", code: "mallar3")

    user =
      Kjogvi.AccountsFixtures.user_fixture(default_book_signature: "#{book.slug}/#{book.version}")

    {user, Ornitho.Schema.Taxon.key(%{mallard | book: book})}
  end

  defp fetched(observations) do
    %{
      "observ_date" => "2026-09-19",
      "start_time" => "07:05",
      "protocol" => "Traveling",
      "duration_minutes" => 95,
      "distance_kms" => 3.2,
      "area_acres" => nil,
      "observers" => 1,
      "notes" => nil,
      "complete" => true,
      "observations" => observations
    }
  end

  defp mallard_obs(overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Mallard",
        "species_code" => "mallar3",
        "count" => "12",
        "comments" => "V",
        "obs_id" => "OBS1"
      },
      overrides
    )
  end

  describe "enabled?/1" do
    test "is off by default and follows set_enabled/2" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      refute Birdnik.enabled?(user)

      :ok = Birdnik.set_enabled(user, true)
      assert Birdnik.enabled?(user)

      :ok = Birdnik.set_enabled(user, false)
      refute Birdnik.enabled?(user)
    end
  end

  describe "apply_preload/2" do
    test "stores pushed checklists and broadcasts" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      Birdnik.subscribe(user)

      assert {:ok, 2} = Birdnik.apply_preload(user, [preload_row("S1"), preload_row("S2")])

      assert [
               %{external_id: "S2"},
               %{external_id: "S1", location_name: "Brovary", country: "Ukraine"}
             ] = Birdnik.list_reviewable(user)

      assert_received {:birdnik, :preloaded, 2}
    end

    test "records the preload time" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      assert Birdnik.last_preload_at(user) == nil

      Birdnik.apply_preload(user, [])
      first = Birdnik.last_preload_at(user)
      assert %DateTime{} = first

      Birdnik.apply_preload(user, [])
      assert DateTime.after?(Birdnik.last_preload_at(user), first)
    end

    test "keeps review state, removes stale pending and failed, skips imported" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      location = insert(:location)

      kept = insert(:external_checklist, user: user, external_id: "S1", location_id: location.id)
      insert(:external_checklist, user: user, external_id: "S2")
      insert(:external_checklist, user: user, external_id: "S3", status: :requested)
      insert(:external_checklist, user: user, external_id: "S5", status: :failed)

      Kjogvi.BirdingFixtures.checklist_fixture(user: user, location_id: location.id)
      |> Ecto.Changeset.change(ebird_id: "S4")
      |> Repo.update!()

      assert {:ok, 1} =
               Birdnik.apply_preload(user, [
                 preload_row("S1", %{"location" => "Renamed"}),
                 preload_row("S4")
               ])

      assert [s3, s1] = Birdnik.list_reviewable(user)
      assert s1.id == kept.id
      assert s1.location_name == "Renamed"
      assert s1.location_id == location.id
      assert s3.external_id == "S3"
    end

    test "stores long display text" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      name = String.duplicate("Long location name ", 20)

      assert {:ok, 1} = Birdnik.apply_preload(user, [preload_row("S1", %{"location" => name})])
      assert [%{location_name: ^name}] = Birdnik.list_reviewable(user)
    end

    @tag :capture_log
    test "rejects a list with a malformed row, keeping the stored checklists" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      insert(:external_checklist, user: user, external_id: "S1")
      Birdnik.subscribe(user)

      for bad_row <- [
            preload_row("S2", %{"time" => 715}),
            preload_row(""),
            Map.delete(preload_row("S2"), "external_id"),
            "S2"
          ] do
        assert {:error, "Birdnik sent checklists in an unexpected format."} =
                 Birdnik.apply_preload(user, [preload_row("S3"), bad_row])

        assert_received {:birdnik, :preload_failed,
                         "Birdnik sent checklists in an unexpected format."}
      end

      assert [%{external_id: "S1"}] = Birdnik.list_reviewable(user)
      assert Birdnik.last_preload_at(user) == nil
    end

    test "does not skip a checklist another user has under the same eBird id" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      insert(:checklist, ebird_id: "S1")

      assert {:ok, 1} = Birdnik.apply_preload(user, [preload_row("S1")])
      assert [%{external_id: "S1"}] = Birdnik.list_reviewable(user)
    end

    test "matches a location mapped from the user's eBird data" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      insert(:ebird_location, code: "UA", name: "Ukraine")
      insert(:ebird_subdivision1, code: "UA-30", country_code: "UA", name: "Kyiv Oblast")
      location = insert(:location)
      [first, second] = insert_pair(:location)

      insert(:ebird_user_location,
        user: user,
        name: "Brovary",
        county: "Brovarskyi",
        state: "UA-30",
        location: location
      )

      for location <- [first, second] do
        insert(:ebird_user_location,
          user: user,
          name: "Ambiguous",
          county: "Brovarskyi",
          state: "UA-30",
          location: location
        )
      end

      insert(:ebird_user_location,
        name: "Elsewhere",
        county: "Brovarskyi",
        state: "UA-30",
        location: location
      )

      Birdnik.apply_preload(user, [
        preload_row("S1"),
        preload_row("S2", %{"location" => "Ambiguous"}),
        preload_row("S3", %{"location" => "Elsewhere"})
      ])

      assert [%{location_id: nil}, %{location_id: nil}, %{location_id: location_id}] =
               Birdnik.list_reviewable(user)

      assert location_id == location.id
    end

    test "falls back to the user's one location of the same name" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      location = insert(:location, name_en: "Brovary", user: user)
      insert(:location, name_en: "Elsewhere", user: Kjogvi.AccountsFixtures.user_fixture())
      insert_pair(:location, name_en: "Twice", user: user)

      Birdnik.apply_preload(user, [
        preload_row("S1"),
        preload_row("S2", %{"location" => "Elsewhere"}),
        preload_row("S3", %{"location" => "Twice"})
      ])

      assert [%{location_id: nil}, %{location_id: nil}, %{location_id: location_id}] =
               Birdnik.list_reviewable(user)

      assert location_id == location.id
    end

    test "does not touch another user's checklists" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      other = Kjogvi.AccountsFixtures.user_fixture()
      insert(:external_checklist, user: other, external_id: "S1")

      Birdnik.apply_preload(user, [])

      assert [%{external_id: "S1"}] = Birdnik.list_reviewable(other)
    end
  end

  describe "list_reviewable/1" do
    test "suggests the location of the county, state/province or country as a new location's parent" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      country = insert(:country)
      state = insert(:location, location_type: :subdivision1)
      county = insert(:location, location_type: :subdivision2)

      insert(:ebird_location, code: "CA", name: "Canada", location: country)
      insert(:ebird_location, code: "US", name: "United States")

      insert(:ebird_subdivision1,
        code: "CA-MB",
        country_code: "CA",
        name: "Manitoba",
        location: state
      )

      insert(:ebird_subdivision1, code: "US-MB", country_code: "US", name: "Manitoba")

      insert(:ebird_subdivision2,
        code: "CA-MB-EL",
        subnational1_code: "CA-MB",
        name: "Winnipeg",
        location: county
      )

      in_county =
        insert(:external_checklist,
          user: user,
          county: "Winnipeg",
          state_prov: "Manitoba",
          country: "Canada"
        )

      in_state =
        insert(:external_checklist,
          user: user,
          county: "Interlake",
          state_prov: "Manitoba",
          country: "Canada"
        )

      in_country =
        insert(:external_checklist, user: user, state_prov: "Ontario", country: "Canada")

      ambiguous =
        insert(:external_checklist, user: user, county: "Winnipeg", state_prov: "Manitoba")

      parents = Map.new(Birdnik.list_reviewable(user), &{&1.id, &1.suggested_parent_id})

      assert parents == %{
               in_county.id => county.id,
               in_state.id => state.id,
               in_country.id => country.id,
               ambiguous.id => nil
             }
    end
  end

  describe "request_import/2" do
    test "requests checklists with a location and marks them requested" do
      user = link_birdnik(Kjogvi.AccountsFixtures.user_fixture())
      location = insert(:location)
      with_location = insert(:external_checklist, user: user, location_id: location.id)
      insert(:external_checklist, user: user)

      Req.Test.stub(Birdnik.Client, fn conn ->
        assert conn.request_path == "/fetches"
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer birdnik-token"]
        {:ok, body, conn} = Plug.Conn.read_body(conn)

        assert Jason.decode!(body) == %{
                 "credentials" => %{"username" => "birder", "password" => "secret"},
                 "external_ids" => [with_location.external_id],
                 "callback_url" => "http://cb"
               }

        Plug.Conn.send_resp(conn, 202, "")
      end)

      assert {:ok, [_]} = Birdnik.request_import(user, "http://cb")
      assert Repo.reload!(with_location).status == :requested
    end

    test "marks checklists failed when Birdnik rejects the request" do
      user = link_birdnik(Kjogvi.AccountsFixtures.user_fixture())
      checklist = insert(:external_checklist, user: user, location: build(:location))

      Req.Test.stub(Birdnik.Client, &Plug.Conn.send_resp(&1, 401, ""))

      assert {:error, "Birdnik responded with 401."} = Birdnik.request_import(user, "http://cb")
      assert %{status: :failed, error: "Birdnik responded with 401."} = Repo.reload!(checklist)
    end

    test "fails without a linked Birdnik account, leaving checklists pending" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      checklist = insert(:external_checklist, user: user, location: build(:location))

      assert {:error, "No Birdnik account linked." <> _} =
               Birdnik.request_import(user, "http://cb")

      assert Repo.reload!(checklist).status == :pending
    end

    test "does nothing without checklists to import" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      insert(:external_checklist, user: user)

      assert {:ok, []} = Birdnik.request_import(user, "http://cb")
    end
  end

  describe "request_preload/2" do
    test "posts the credentials and callback URL" do
      Req.Test.stub(Birdnik.Client, fn conn ->
        assert conn.request_path == "/preloads"
        {:ok, body, conn} = Plug.Conn.read_body(conn)

        assert Jason.decode!(body) == %{
                 "credentials" => %{"username" => "birder", "password" => "secret"},
                 "callback_url" => "http://cb"
               }

        Plug.Conn.send_resp(conn, 202, "")
      end)

      user = link_birdnik(Kjogvi.AccountsFixtures.user_fixture())
      assert :ok = Birdnik.request_preload(user, "http://cb")
    end

    test "fails without a linked Birdnik account" do
      user = Kjogvi.AccountsFixtures.user_fixture()

      assert {:error, "No Birdnik account linked." <> _} =
               Birdnik.request_preload(user, "http://cb")

      {:ok, _} =
        Kjogvi.ExternalAccounts.save_external_account(user, :birdnik, %{"username" => "birder"})

      assert {:error, "No Birdnik account linked." <> _} =
               Birdnik.request_preload(user, "http://cb")
    end
  end

  describe "set_locations/2" do
    test "sets and clears locations" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      location = insert(:location)
      a = insert(:external_checklist, user: user)
      b = insert(:external_checklist, user: user, location_id: location.id)

      Birdnik.set_locations(user, %{
        to_string(a.id) => to_string(location.id),
        to_string(b.id) => ""
      })

      assert Repo.reload!(a).location_id == location.id
      assert Repo.reload!(b).location_id == nil
    end
  end

  describe "import_checklist/3" do
    test "creates a checklist at the picked location" do
      {user, mallard_key} = user_with_book()
      location = insert(:location)

      external =
        insert(:external_checklist, user: user, location_id: location.id, status: :requested)

      Birdnik.subscribe(user)

      assert {:ok, checklist} =
               Birdnik.import_checklist(
                 user,
                 external.external_id,
                 {:ok, fetched([mallard_obs()])}
               )

      checklist = Repo.preload(checklist, :observations)
      assert checklist.ebird_id == external.external_id
      assert checklist.location_id == location.id
      assert checklist.user_id == user.id
      assert checklist.effort_type == "TRAVEL"

      assert [%{taxon_key: ^mallard_key, voice: true, ebird_obs_id: "OBS1"}] =
               checklist.observations

      assert %{status: :imported, checklist_id: checklist_id} = Repo.reload!(external)
      assert checklist_id == checklist.id
      assert_received {:birdnik, :checklist_updated, %{status: :imported}}
    end

    test "records completeness but not motorless or heard only when the user records none" do
      {user, _mallard_key} = user_with_book()

      insert(:user_preferences,
        user: user,
        record_motorless: false,
        record_ebird_complete: false,
        record_heard_only: false
      )

      external =
        insert(:external_checklist,
          user: user,
          location_id: insert(:location).id,
          status: :requested
        )

      data = Map.put(fetched([mallard_obs()]), "notes", "ML")

      assert {:ok, checklist} = Birdnik.import_checklist(user, external.external_id, {:ok, data})
      assert %{ebird_complete: true, motorless: false, notes: "ML"} = checklist

      assert [%{voice: false, notes: "V"}] = Repo.preload(checklist, :observations).observations
    end

    test "remembers the picked location for the eBird location" do
      {user, _} = user_with_book()
      location = insert(:location)
      insert(:ebird_location, code: "UA", name: "Ukraine")
      insert(:ebird_subdivision1, code: "UA-30", country_code: "UA", name: "Kyiv Oblast")

      external =
        insert(:external_checklist,
          user: user,
          location_id: location.id,
          location_name: "Brovary",
          county: "Brovarskyi",
          state_prov: "Kyiv Oblast",
          country: "Ukraine"
        )

      data = Map.merge(fetched([]), %{"loc_id" => "L123", "lat" => 50.51, "lon" => 30.79})
      {:ok, _} = Birdnik.import_checklist(user, external.external_id, {:ok, data})

      assert [user_location] = Repo.all(Kjogvi.Ebird.UserLocation)

      assert %{
               ebird_loc_id: "L123",
               name: "Brovary",
               county: "Brovarskyi",
               state: "UA-30",
               location_id: location_id
             } = user_location

      assert location_id == location.id
      assert Decimal.equal?(user_location.lat, "50.51")
    end

    test "keeps an eBird location's mapping, filling in a missing one" do
      {user, _} = user_with_book()
      [picked, mapped] = insert_pair(:location)
      kept = insert(:ebird_user_location, user: user, ebird_loc_id: "L1", location: mapped)
      filled = insert(:ebird_user_location, user: user, ebird_loc_id: "L2")

      for loc_id <- ["L1", "L2"] do
        external =
          insert(:external_checklist,
            user: user,
            location_id: picked.id,
            location_name: "Brovary"
          )

        data = Map.put(fetched([]), "loc_id", loc_id)
        {:ok, _} = Birdnik.import_checklist(user, external.external_id, {:ok, data})
      end

      assert Repo.reload!(kept).location_id == mapped.id
      assert Repo.reload!(filled).location_id == picked.id
    end

    test "deletes the imported external checklist along with its checklist" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))

      {:ok, checklist} =
        Birdnik.import_checklist(user, external.external_id, {:ok, fetched([])})

      Repo.delete!(checklist)

      assert Repo.reload(external) == nil
    end

    test "matches a taxon by species code when the name is unknown" do
      {user, mallard_key} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))

      assert {:ok, checklist} =
               Birdnik.import_checklist(
                 user,
                 external.external_id,
                 {:ok, fetched([mallard_obs(%{"name" => "Mallard (Northern)"})])}
               )

      assert [%{taxon_key: ^mallard_key}] = Repo.preload(checklist, :observations).observations
    end

    test "fails on unknown taxa" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))
      obs = mallard_obs(%{"name" => "Dodo", "species_code" => "dodo1"})

      assert {:error, {:failed, "Unknown taxa: Dodo (dodo1)."}} =
               Birdnik.import_checklist(user, external.external_id, {:ok, fetched([obs])})

      assert %{status: :failed} = Repo.reload!(external)
      assert Repo.aggregate(Checklist, :count) == 0
    end

    test "records an error pushed by Birdnik" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      external = insert(:external_checklist, user: user, location: build(:location))

      {result, log} =
        ExUnit.CaptureLog.with_log(fn ->
          Birdnik.import_checklist(user, external.external_id, {:error, "Timeout"})
        end)

      assert {:error, {:failed, "Birdnik could not fetch the checklist from eBird."}} = result
      assert log =~ "Timeout"

      assert %{status: :failed, error: "Birdnik could not fetch the checklist from eBird."} =
               Repo.reload!(external)
    end

    test "fails on a checklist in an unexpected format" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))
      data = Map.put(fetched([mallard_obs()]), "start_time", "7:05 AM")

      {result, log} =
        ExUnit.CaptureLog.with_log(fn ->
          Birdnik.import_checklist(user, external.external_id, {:ok, data})
        end)

      assert {:error, {:failed, "Birdnik sent a checklist in an unexpected format."}} = result
      assert log =~ "7:05 AM"
      assert %{status: :failed} = Repo.reload!(external)
      assert Repo.aggregate(Checklist, :count) == 0
    end

    test "fails without a location" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user)

      assert {:error, {:failed, "No location selected."}} =
               Birdnik.import_checklist(user, external.external_id, {:ok, fetched([])})
    end

    test "marks imported a checklist the user already has under its eBird id" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))
      checklist = insert(:checklist, user: user, ebird_id: external.external_id)
      Birdnik.subscribe(user)

      assert {:error, :already_imported} =
               Birdnik.import_checklist(user, external.external_id, {:ok, fetched([])})

      assert %{status: :imported, error: nil, checklist_id: checklist_id} =
               Repo.reload!(external)

      assert checklist_id == checklist.id
      assert Repo.aggregate(Checklist, :count) == 1
      assert_received {:birdnik, :checklist_updated, %{status: :imported}}
    end

    test "imports a checklist another user has under the same eBird id" do
      {user, _} = user_with_book()
      external = insert(:external_checklist, user: user, location: build(:location))
      insert(:checklist, ebird_id: external.external_id)

      assert {:ok, %Checklist{}} =
               Birdnik.import_checklist(user, external.external_id, {:ok, fetched([])})

      assert Repo.reload!(external).status == :imported
    end

    test "rejects unknown and already imported checklists" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      imported = insert(:external_checklist, user: user, status: :imported)

      assert {:error, :not_found} =
               Birdnik.import_checklist(user, "S-unknown", {:ok, fetched([])})

      assert {:error, :already_imported} =
               Birdnik.import_checklist(user, imported.external_id, {:ok, fetched([])})
    end
  end
end
