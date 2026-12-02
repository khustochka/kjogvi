defmodule Ornitho.Finder.Taxon do
  @moduledoc """
  Functions for fetching Taxa.
  """

  import Ecto.Query

  alias Ornitho.Query
  alias Ornitho.Schema.Book
  alias Ornitho.Schema.Taxon

  @search_results_limit 10
  @default_page_size 25

  @doc "All taxa in a book"
  @spec all(Book.t()) :: [Taxon.t()]
  def all(book) do
    Query.Taxon.by_book(book)
    |> Ornitho.Repo.all()
  end

  @doc "Find a taxon in a book by scientific name"
  @spec by_name_sci(Book.t(), String.t()) :: Taxon.t() | nil
  def by_name_sci(book, name_sci) do
    Query.Taxon.by_book(book)
    |> where(name_sci: ^name_sci)
    |> Ornitho.Repo.one()
  end

  @doc "Find a taxon in a book by code"
  @spec by_code(Book.t(), String.t()) :: Taxon.t() | nil
  def by_code(book, code) do
    Query.Taxon.by_book(book)
    |> where(code: ^code)
    |> Ornitho.Repo.one()
  end

  @doc "Find a taxon in a book by code, raise if not found"
  def by_code!(book, code) do
    Query.Taxon.by_book(book)
    |> where(code: ^code)
    |> Ornitho.Repo.one!()
  end

  @doc "Find a taxon in a book by code, raise if not found"
  def by_concept_id(concept_id) do
    Taxon
    |> where(taxon_concept_id: ^concept_id)
    |> Ornitho.Repo.all()
  end

  @doc "Find taxa in a book by a list of codes"
  def by_codes(book, codes) do
    Query.Taxon.by_book(book)
    |> where([t], t.code in ^codes)
    |> Ornitho.Repo.all()
  end

  @doc "Find taxa in a book by a list of English names"
  def by_names_en(book, names) do
    Query.Taxon.by_book(book)
    |> where([t], t.name_en in ^names)
    |> Ornitho.Repo.all()
  end

  @doc "Search for taxa in a book that match a search term"
  def search(book, search_term, opts \\ []) do
    limit = opts[:limit] || @search_results_limit

    Query.Taxon.by_book(book)
    |> Query.Taxon.ordered()
    |> limit(^limit)
    |> Query.Taxon.search(search_term)
    |> Ornitho.Repo.all()
  end

  @doc """
  A page of taxa from a book, ordered by `sort_order`.

  Returns `{taxa, %Flop.Meta{}}`; the meta carries `total_pages` and
  `has_next_page?`.
  """
  def page(book, opts \\ []) do
    flop = %Flop{
      page: opts[:page] || 1,
      page_size: opts[:page_size] || @default_page_size,
      order_by: [:sort_order],
      order_directions: [:asc]
    }

    Query.Taxon.by_book(book)
    |> Ornitho.Repo.flop(flop)
  end

  def with_parent_species({entries, %Flop.Meta{} = meta}) do
    {with_parent_species(entries), meta}
  end

  def with_parent_species(taxon_or_taxa) do
    taxon_or_taxa
    |> Ornitho.Repo.preload(:parent_species)
  end

  def with_book(taxon_or_taxa) do
    taxon_or_taxa
    |> Ornitho.Repo.preload(:book)
  end

  def with_child_taxa(taxon_or_taxa) do
    taxon_or_taxa
    |> Ornitho.Repo.preload(:child_taxa)
  end
end
