defmodule KjogviWeb.Paths.LifelistTest do
  use KjogviWeb.ConnCase, async: true

  import KjogviWeb.Paths.LifelistPath

  alias Kjogvi.Scope

  describe "lifelist_path/2 for the :community section" do
    setup do
      %{scope: %Scope{area: :community}}
    end

    test "no filter", %{scope: scope} do
      assert lifelist_path(scope) == "/community/lifelist"
    end

    test "year filter", %{scope: scope} do
      assert lifelist_path(scope, year: 2023) == "/community/lifelist/2023"
    end

    test "location filter", %{scope: scope} do
      location = insert(:location, slug: "ukraine")
      assert lifelist_path(scope, location: location) == "/community/lifelist/ukraine"
    end

    test "year and location filter", %{scope: scope} do
      location = insert(:location, slug: "ukraine")

      assert lifelist_path(scope, year: 2023, location: location) ==
               "/community/lifelist/2023/ukraine"
    end

    test "taxonomy sort is carried in the query", %{scope: scope} do
      assert lifelist_path(scope, sort: :taxonomy) == "/community/lifelist?sort=taxonomy"
    end
  end

  describe "lifelist_path/2 routes by section" do
    test "a standalone site has its lifelist at the top level" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      scope = %Scope{area: :user, subject_user: user, standalone: true}
      location = insert(:location, slug: "ukraine")

      assert lifelist_path(scope) == "/lifelist"
      assert lifelist_path(scope, year: 2023) == "/lifelist/2023"
      assert lifelist_path(scope, location: location) == "/lifelist/ukraine"
      assert lifelist_path(scope, year: 2023, location: location) == "/lifelist/2023/ukraine"
      assert lifelist_path(scope, sort: :taxonomy) == "/lifelist?sort=taxonomy"
    end

    test "the :user section points to the public user URL space" do
      user = Kjogvi.AccountsFixtures.user_fixture()
      scope = %Scope{area: :user, subject_user: user}

      assert lifelist_path(scope) == "/users/#{user.nickname}/lifelist"
    end

    test "the :private section points to the /my URL space" do
      scope = %Scope{area: :private}

      assert lifelist_path(scope) == "/my/lifelist"
    end
  end

  describe "lifelist_path/2 with a book" do
    setup do
      %{scope: %Scope{area: :private}, book: Ornitho.Factory.insert(:book)}
    end

    test "points to /my/taxa/lifelist with the book in the query", %{scope: scope, book: book} do
      assert lifelist_path(scope, book: book) ==
               "/my/taxa/lifelist?book=ebird%2F#{book.version}"
    end

    test "carries year, location, and species_only", %{scope: scope, book: book} do
      location = insert(:location, slug: "ukraine")

      assert lifelist_path(scope, book: book, year: 2023, location: location, species_only: true) ==
               "/my/taxa/lifelist/2023/ukraine?book=ebird%2F#{book.version}&species_only=true"
    end
  end
end
