defmodule KjogviWeb.Live.My.Imports.Birdnik do
  @moduledoc """
  Review and import of external checklists from Birdnik (`Kjogvi.Birdnik`).

  Preload and import requests are answered by Birdnik asynchronously, through
  the external checklists API
  (`KjogviWeb.Api.ExternalChecklistsController`); the component follows
  the results broadcast on the user's Birdnik topic. A location picked for a
  checklist is saved right away; the list is a form so Cmd/Ctrl+Enter (see
  `assets/js/submit_shortcut.js`) requests the import. A preload Birdnik does not answer within
  `@preload_timeout` is reported as failed; a later answer still applies.
  """

  use KjogviWeb, :live_component

  alias Kjogvi.Birdnik
  alias Kjogvi.Birdnik.ExternalChecklist
  alias Kjogvi.Geo.Location
  alias KjogviWeb.Live.Components.LocationAutocomplete

  @component_id "birdnik-import"
  @preload_timeout :timer.minutes(2)

  @doc """
  Whether the user gets the component; its event hook is attached only then.
  """
  def available?(user), do: Kjogvi.Accounts.admin?(user) and Birdnik.configured?()

  def on_mount(:attach, _params, _session, %{assigns: assigns} = socket) do
    {:cont,
     if available?(assigns.current_scope.current_user) do
       attach_hook(socket, :birdnik_events, :handle_info, &handle_event_message/2)
     else
       socket
     end}
  end

  defp handle_event_message({:birdnik, _, _} = event, socket) do
    send_update(__MODULE__, id: @component_id, birdnik_event: event)
    {:halt, socket}
  end

  defp handle_event_message(_msg, socket), do: {:cont, socket}

  def update(
        %{autocomplete_select: %{params: %{"checklist_id" => id, "result" => location}}},
        socket
      ) do
    {:ok, save_location(socket, id, location)}
  end

  def update(%{autocomplete_clear: %{params: %{"checklist_id" => id}}}, socket) do
    {:ok, save_location(socket, id, nil)}
  end

  def update(%{birdnik_event: {:birdnik, :preloaded, count}}, socket) do
    {:ok,
     socket
     |> assign_list()
     |> assign(:message, {:info, "Preload done: #{count} checklists."})}
  end

  # Only the latest request's timeout counts, and only while still waiting for it.
  def update(%{birdnik_event: {:birdnik, :preload_timeout, attempt}}, socket) do
    case socket.assigns do
      %{preload_attempt: ^attempt, message: {:busy, _}} ->
        {:ok,
         assign(
           socket,
           :message,
           {:error, "Birdnik has not answered the preload request. Try again later."}
         )}

      _ ->
        {:ok, socket}
    end
  end

  def update(%{birdnik_event: {:birdnik, :preload_failed, error}}, socket) do
    {:ok, assign(socket, :message, {:error, "Preload failed: #{error}"})}
  end

  # The broadcast checklist lacks the preloaded location and suggested parent, so the listed ones are kept.
  def update(%{birdnik_event: {:birdnik, :checklist_updated, updated}}, socket) do
    checklists =
      Enum.map(socket.assigns.checklists, fn
        %{id: id} = listed when id == updated.id ->
          %{updated | location: listed.location, suggested_parent_id: listed.suggested_parent_id}

        listed ->
          listed
      end)

    {:ok, assign(socket, :checklists, checklists)}
  end

  def update(%{id: id, user: user, scope: scope}, socket) do
    {:ok,
     socket
     |> assign(:id, id)
     |> assign(:user, user)
     |> assign(:scope, scope)
     |> assign_new(:message, fn -> nil end)
     |> assign_new(:preload_attempt, fn -> 0 end)
     |> assign_new(:checklists, fn ->
       Birdnik.subscribe(user)
       Birdnik.list_reviewable(user)
     end)
     |> assign(:last_preload_at, Birdnik.last_preload_at(user))}
  end

  def handle_event("preload", _params, %{assigns: %{user: user}} = socket) do
    case Birdnik.request_preload(
           user,
           callback_url(~p"/api/external_checklists/users/#{user.id}/preloads")
         ) do
      :ok ->
        attempt = socket.assigns.preload_attempt + 1
        Process.send_after(self(), {:birdnik, :preload_timeout, attempt}, @preload_timeout)

        {:noreply,
         assign(socket,
           preload_attempt: attempt,
           message: {:busy, "Waiting for Birdnik to preload the checklists…"}
         )}

      {:error, error} ->
        {:noreply, assign(socket, :message, {:error, "Preload request failed: #{error}"})}
    end
  end

  def handle_event("import", _params, %{assigns: %{user: user}} = socket) do
    message =
      case Birdnik.request_import(
             user,
             callback_url(~p"/api/external_checklists/users/#{user.id}/checklists")
           ) do
        {:ok, []} -> {:info, "No checklists with a location to import."}
        {:ok, checklists} -> {:info, "Import of #{length(checklists)} checklists requested."}
        {:error, error} -> {:error, "Import request failed: #{error}"}
      end

    {:noreply, assign(socket, :message, message)}
  end

  def render(assigns) do
    ~H"""
    <div>
      <div class="flex flex-wrap items-center gap-x-6 gap-y-2 mb-4">
        <.button
          id="birdnik-preload"
          phx-click="preload"
          phx-target={@myself}
          phx-disable-with="Requesting…"
        >
          Preload
        </.button>
        <p id="birdnik-last-preload" class="text-sm text-zinc-600">
          Last preloaded: {format_preload_time(@last_preload_at)}
        </p>
      </div>

      <div id="birdnik-message" role="status" aria-live="polite">
        <div
          :if={@message}
          class={["mb-6 flex items-start gap-2.5 rounded-lg px-4 py-3", message_class(@message)]}
        >
          <.icon name={message_icon(@message)} class={message_icon_class(@message)} />
          <p class="text-sm">{message_text(@message)}</p>
        </div>
      </div>

      <p :if={@checklists == []} id="birdnik-empty">No checklists to review.</p>

      <form
        :if={@checklists != []}
        id="birdnik-import-form"
        phx-submit="import"
        phx-target={@myself}
      >
        <table
          id="birdnik-checklists"
          class="block md:table w-full mb-6 text-sm"
        >
          <thead class="hidden md:table-header-group">
            <tr class="text-left font-header text-zinc-600">
              <th class="pb-2 pr-4 font-medium">ID</th>
              <th class="pb-2 pr-4 font-medium">Date/time</th>
              <th class="pb-2 pr-4 font-medium">Location</th>
              <th class="pb-2 pr-4 font-medium">Status</th>
              <th class="pb-2 font-medium">Select location</th>
            </tr>
          </thead>
          <tbody class="block md:table-row-group">
            <tr
              :for={checklist <- @checklists}
              id={"birdnik-checklist-#{checklist.id}"}
              class="block md:table-row border-t border-slate-200 py-3 md:py-0 align-top"
            >
              <td class="block md:table-cell md:py-2 md:pr-4">
                <a
                  href={ExternalChecklist.link_url(checklist)}
                  target="_blank"
                  rel="noopener"
                  tabindex="-1"
                >{checklist.external_id}</a>
              </td>
              <td class="block md:table-cell md:py-2 md:pr-4 md:whitespace-nowrap">
                {checklist.time}
              </td>
              <td class="block md:table-cell md:py-2 md:pr-4">
                <span class="block text-base font-medium text-zinc-900">{checklist.location_name}</span>
                <span class="block text-zinc-600">{region(checklist)}</span>
              </td>
              <td
                id={"birdnik-checklist-#{checklist.id}-status"}
                class="block md:table-cell md:py-2 md:pr-4"
              >
                <div class="md:w-40">
                  <span class={["whitespace-nowrap font-medium", status_class(checklist)]}>
                    <.icon name={status_icon(checklist)} class={status_icon_class(checklist)} />
                    {status_text(checklist)}
                  </span>
                  <span :if={checklist.status == :failed} class="block text-red-700">
                    {checklist.error}
                  </span>
                </div>
              </td>
              <td class="block md:table-cell pt-2 md:py-1.5 md:min-w-80">
                <LocationAutocomplete.location_autocomplete
                  :if={checklist.status != :imported}
                  id={"birdnik-location-#{checklist.id}"}
                  aria_label={"Location for #{checklist.external_id}"}
                  compact
                  current_value={location_display(checklist)}
                  on_select_event="birdnik_location"
                  on_select_params={%{"checklist_id" => checklist.id}}
                  notify_to={{__MODULE__, @id}}
                  scope={@scope}
                  filter={Location.Filter.for_checklist_input()}
                />
                <.link
                  :if={checklist.status != :imported and checklist.location_name}
                  id={"birdnik-checklist-#{checklist.id}-new-location"}
                  href={~p"/my/locations/new?#{ExternalChecklist.new_location_params(checklist)}"}
                  target="_blank"
                  rel="noopener"
                  tabindex="-1"
                  class="inline-block mt-1"
                >New location</.link>
                <div :if={checklist.status == :imported}>
                  <.link
                    id={"birdnik-checklist-#{checklist.id}-link"}
                    navigate={~p"/my/checklists/#{checklist.checklist_id}"}
                    class="block font-medium"
                  >Checklist #{checklist.checklist_id}</.link>
                  <span class="block text-zinc-600">{location_display(checklist)}</span>
                </div>
              </td>
            </tr>
          </tbody>
        </table>

        <.button
          id="birdnik-import"
          type="submit"
          phx-disable-with="Requesting…"
          aria-keyshortcuts="Meta+Enter Control+Enter"
        >
          Import
        </.button>
      </form>
    </div>
    """
  end

  defp save_location(%{assigns: %{user: user}} = socket, id, location) do
    :ok = Birdnik.set_locations(user, %{to_string(id) => location && location.id})

    checklists =
      Enum.map(socket.assigns.checklists, fn
        %{id: ^id} = checklist ->
          %{checklist | location_id: location && location.id, location: location}

        checklist ->
          checklist
      end)

    assign(socket, :checklists, checklists)
  end

  defp assign_list(%{assigns: %{user: user}} = socket) do
    socket
    |> assign(:checklists, Birdnik.list_reviewable(user))
    |> assign(:last_preload_at, Birdnik.last_preload_at(user))
  end

  defp callback_url(path) do
    String.trim_trailing(Birdnik.callback_base_url() || KjogviWeb.Endpoint.url(), "/") <> path
  end

  defp region(checklist) do
    [checklist.county, checklist.state_prov, checklist.country]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp location_display(%{location: %Location{} = location}),
    do: Location.long_name(:private, location)

  defp location_display(_checklist), do: ""

  defp status_text(%{status: :pending}), do: "Pending"
  defp status_text(%{status: :requested}), do: "Requested"
  defp status_text(%{status: :imported}), do: "Imported"
  defp status_text(%{status: :failed}), do: "Failed"

  defp status_icon(%{status: :pending}), do: "hero-clock-solid"
  defp status_icon(%{status: :requested}), do: "hero-arrow-path"
  defp status_icon(%{status: :imported}), do: "hero-check-circle-solid"
  defp status_icon(%{status: :failed}), do: "hero-exclamation-circle-solid"

  defp status_icon_class(%{status: :requested}), do: "h-5 w-5 animate-spin"
  defp status_icon_class(_checklist), do: "h-5 w-5"

  defp status_class(%{status: :pending}), do: "text-zinc-500"
  defp status_class(%{status: :requested}), do: "text-sky-600"
  defp status_class(%{status: :imported}), do: "text-forest-500"
  defp status_class(%{status: :failed}), do: "text-red-600"

  defp message_text({_kind, text}), do: text

  defp message_icon({:busy, _}), do: "hero-arrow-path"
  defp message_icon({:info, _}), do: "hero-check-circle"
  defp message_icon({:error, _}), do: "hero-exclamation-circle"

  defp message_icon_class({:busy, _}), do: "mt-0.5 h-5 w-5 shrink-0 animate-spin"
  defp message_icon_class(_message), do: "mt-0.5 h-5 w-5 shrink-0"

  defp message_class({:busy, _}), do: "bg-sky-50 text-sky-800"
  defp message_class({:info, _}), do: "bg-forest-50 text-forest-800"
  defp message_class({:error, _}), do: "bg-rose-50 text-rose-900"

  defp format_preload_time(nil), do: "unknown"
  defp format_preload_time(datetime), do: Calendar.strftime(datetime, "%-d %b %Y %H:%M UTC")
end
