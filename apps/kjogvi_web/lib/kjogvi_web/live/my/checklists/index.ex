defmodule KjogviWeb.Live.My.Checklists.Index do
  @moduledoc false

  use KjogviWeb, :live_view

  alias Kjogvi.Accounts
  alias Kjogvi.Birding
  alias Kjogvi.Birding.ChecklistSearch.Filter
  alias KjogviWeb.Live.Components.ChecklistSearchFilter

  @checklists_per_page 20

  @impl true
  def mount(_params, _session, socket) do
    {
      :ok,
      socket
      |> assign(:page_title, "Checklists")
      |> assign(
        :preferences,
        Accounts.get_user_preferences(socket.assigns.current_scope.current_user)
      )
    }
  end

  # The URL is the single source of truth for the filter: it carries the filter
  # as query params (so a filtered view is linkable and survives reload/back),
  # and `handle_params` rebuilds the filter + taxon label from them on every nav.
  @impl true
  def handle_params(params, _url, socket) do
    page = page_number(params)

    {filter, taxon_label} = Birding.checklist_filter_from_params(params)
    filter = drop_unrecorded(filter, socket.assigns.preferences)

    {
      :noreply,
      socket
      |> assign(:page, page)
      |> assign(:filter, filter)
      |> assign(:taxon_label, taxon_label)
      |> load_checklists()
    }
  end

  @impl true
  def handle_event("delete", %{"id" => id}, %{assigns: assigns} = socket) do
    checklist = Birding.fetch_checklist_for_edit(assigns.current_scope.current_user, id)

    case Birding.delete_checklist(checklist) do
      {:ok, _checklist} ->
        {
          :noreply,
          socket
          |> put_flash(:info, "Checklist ##{checklist.id} deleted.")
          |> load_checklists()
        }

      {:error, :has_observations} ->
        {
          :noreply,
          put_flash(
            socket,
            :error,
            "Checklist ##{checklist.id} has observations and cannot be deleted."
          )
        }
    end
  end

  # Form change/submit both navigate to a new URL carrying the updated filter.
  # Only the form-owned fields (date, checkboxes, radios) are taken from the
  # params; the taxon and location are owned by the autocomplete components (via
  # handle_info) and are preserved from the current filter, so submitting the
  # form never clears them.
  def handle_event(event, %{"filter" => params}, socket)
      when event in ["filter_change", "filter_search"] do
    {:noreply, patch_to_filter(socket, merge_form_fields(socket.assigns.filter, params))}
  end

  def handle_event("filter_reset", _params, socket) do
    {:noreply, patch_to_filter(socket, %Filter{})}
  end

  # Taxon picked: set its key on the filter and navigate. The display label is
  # re-derived from the key in `handle_params`, so it survives a shared URL too.
  @impl true
  def handle_info({:autocomplete_select, "filter_taxon", %{"result" => taxon}}, socket) do
    {:noreply, patch_to_filter(socket, %{socket.assigns.filter | taxon_key: taxon.key})}
  end

  def handle_info({:autocomplete_clear, "filter_taxon", _params}, socket) do
    {:noreply, patch_to_filter(socket, %{socket.assigns.filter | taxon_key: nil})}
  end

  def handle_info({:autocomplete_select, "filter_location", %{"result" => location}}, socket) do
    {:noreply, patch_to_filter(socket, %{socket.assigns.filter | location: location})}
  end

  def handle_info({:autocomplete_clear, "filter_location", _params}, socket) do
    {:noreply, patch_to_filter(socket, %{socket.assigns.filter | location: nil})}
  end

  # Applying a filter always returns to page 1 of the (new) result set, encoded
  # into the URL so the view is linkable. `handle_params` does the actual search.
  defp patch_to_filter(socket, %Filter{} = filter) do
    push_patch(socket, to: ~p"/my/checklists?#{Filter.to_params(filter)}")
  end

  # Ignores a voice filter from the URL when its control is hidden.
  defp drop_unrecorded(filter, %{record_heard_only: true}), do: filter
  defp drop_unrecorded(filter, %{record_heard_only: false}), do: %{filter | voice: :all}

  # Updates only the form-owned fields of `filter` from submitted params,
  # leaving taxon/location (owned by the autocomplete components) intact.
  defp merge_form_fields(%Filter{} = filter, params) do
    %{
      filter
      | date: parse_date(params["date"]),
        include_subregions: checked?(params["include_subregions"]),
        unresolved: checked?(params["unresolved"]),
        exclude_subspecies: checked?(params["exclude_subspecies"]),
        voice: parse_voice(params["voice"]),
        hidden: checked?(params["hidden"])
    }
  end

  defp parse_date(nil), do: nil
  defp parse_date(""), do: nil

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp parse_voice("seen"), do: :seen
  defp parse_voice("heard_only"), do: :heard_only
  defp parse_voice(_), do: :all

  defp checked?("true"), do: true
  defp checked?(_), do: false

  defp load_checklists(%{assigns: assigns} = socket) do
    {checklists, meta} =
      Birding.search_checklists(assigns.current_scope.current_user, assigns.filter, %{
        page: assigns.page,
        page_size: @checklists_per_page
      })

    socket
    |> assign(:checklists, checklists)
    |> assign(:meta, meta)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mb-4 flex flex-col items-start gap-4 sm:flex-row sm:items-center sm:justify-between">
        <.h1 class="mt-0! mb-0! leading-none">
          Checklists
        </.h1>
        <.action_button navigate={~p"/my/checklists/new"} icon="hero-plus">New Checklist</.action_button>
      </div>

      <ChecklistSearchFilter.checklist_search_filter
        filter={@filter}
        user={@current_scope.current_user}
        scope={@current_scope}
        taxon_label={@taxon_label}
        preferences={@preferences}
      />

      <p :if={Enum.empty?(@checklists) and Filter.blank?(@filter)} class="text-stone-500">
        No checklists yet.
      </p>
      <p :if={Enum.empty?(@checklists) and not Filter.blank?(@filter)} class="text-stone-500">
        No checklists match the current filter.
      </p>

      <.pagination
        id="checklists-pagination-top"
        meta={@meta}
        path={paginated_checklist_path(@filter)}
        label="Pagination (top)"
        class="mb-2"
        anchor="checklists-pagination-top"
      />

      <.checklist_list
        id="checklists"
        checklists={@checklists}
        preferences={@preferences}
        on_delete="delete"
      />

      <.pagination
        id="checklists-pagination"
        meta={@meta}
        path={paginated_checklist_path(@filter)}
        anchor="checklists-pagination-top"
      />
    </Layouts.app>
    """
  end

  # Page links carry the current filter as query params so paging preserves the
  # active search (and keeps each page linkable).
  defp paginated_checklist_path(%Filter{} = filter) do
    query = Filter.to_params(filter)

    fn
      1 -> ~p"/my/checklists?#{query}"
      page -> ~p"/my/checklists/page/#{page}?#{query}"
    end
  end
end
