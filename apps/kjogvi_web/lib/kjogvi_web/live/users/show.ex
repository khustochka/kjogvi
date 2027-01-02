defmodule KjogviWeb.Live.Users.Show do
  @moduledoc """
  Public profile page for a single user: a birding diary with top lifelists and
  recent logbook additions, scoped to the viewed user.
  """

  use KjogviWeb, :live_view

  import KjogviWeb.Partials
  import KjogviWeb.LogbookComponents

  alias Kjogvi.Birding.Lifelist
  alias Kjogvi.Birding.Logbook
  alias KjogviWeb.Live

  @top_lifelist_num 5
  @default_countries ["canada", "ukraine"]

  @impl true
  def mount(_params, _session, %{assigns: assigns} = socket) do
    scope = assigns.current_scope

    life_list = {
      "Last #{@top_lifelist_num} lifers",
      Lifelist.top(scope, @top_lifelist_num)
    }

    primary_lists = [life_list | latest_year_lists(scope)]

    country_lists =
      @default_countries
      |> Enum.reduce([], fn slug, acc ->
        case Kjogvi.Geo.location_by_slug(slug) do
          nil ->
            acc

          loc ->
            acc ++
              [
                {
                  Live.Lifelist.Presenter.title(location: loc),
                  Lifelist.top(scope, @top_lifelist_num, location: loc)
                }
              ]
        end
      end)

    logbook_entries = Logbook.recent_entries(scope)

    {:ok,
     socket
     |> assign(:page_title, "Birding home")
     |> assign(:lists, primary_lists ++ country_lists)
     |> assign(:logbook_entries, logbook_entries)}
  end

  # Empty when the user has no observations yet.
  defp latest_year_lists(scope) do
    for year <- scope |> Lifelist.years() |> Enum.take(-1) do
      {
        Live.Lifelist.Presenter.title(year: year),
        Lifelist.top(scope, @top_lifelist_num, year: year)
      }
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.h1>
        Birding diary
      </.h1>

      <div class="md:grid md:grid-cols-2 md:gap-x-14 md:gap-y-8">
        <.top_n_list
          :for={{header, lifelist} <- @lists}
          list={lifelist.list}
          total={lifelist.total}
          href={lifelist_path(@current_scope, lifelist.filter)}
          class="mb-8 md:mb-0"
        >
          <:header>{header}</:header>
        </.top_n_list>
      </div>

      <div :if={@logbook_entries != []}>
        <.h2 class="mt-12">Recent additions</.h2>
        <.logbook logbook_entries={@logbook_entries} current_scope={@current_scope} />
      </div>
    </Layouts.app>
    """
  end
end
