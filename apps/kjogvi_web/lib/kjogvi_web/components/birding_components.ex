defmodule KjogviWeb.BirdingComponents do
  @moduledoc """
  Components for birding-related elements of the site, e.g. species links etc.
  """

  use Phoenix.Component
  use KjogviWeb, :verified_routes

  import KjogviWeb.IconComponents
  import KjogviWeb.FormatComponents
  import Kjogvi.Util.Presence

  alias Kjogvi.Geo
  alias Kjogvi.Pages.Species
  alias KjogviWeb.Paths.TaxonPath
  alias Ornitho.Schema.Taxon

  @ebird_checklist_base "https://ebird.org/checklist/"

  @effort_labels %{
    "INCIDENTAL" => "Incidental",
    "STATIONARY" => "Stationary",
    "TRAVEL" => "Traveling",
    "AREA" => "Area",
    "HISTORICAL" => "Historical",
    "BANDING" => "Banding",
    "PELAGIC" => "Pelagic",
    "NOCTURNAL_FLIGHT_CALL" => "Nocturnal flight call",
    "OTHER" => "Other"
  }

  @effort_badge_classes %{
    "INCIDENTAL" => "bg-stone-100 text-stone-600 ring-stone-200",
    "STATIONARY" => "bg-sky-100 text-sky-800 ring-sky-200",
    "TRAVEL" => "bg-forest-100 text-forest-800 ring-forest-200",
    "AREA" => "bg-amber-100 text-amber-800 ring-amber-200",
    "HISTORICAL" => "bg-violet-100 text-violet-800 ring-violet-200",
    "BANDING" => "bg-rose-100 text-rose-800 ring-rose-200",
    "PELAGIC" => "bg-cyan-100 text-cyan-800 ring-cyan-200",
    "NOCTURNAL_FLIGHT_CALL" => "bg-indigo-100 text-indigo-800 ring-indigo-200",
    "OTHER" => "bg-stone-100 text-stone-600 ring-stone-200"
  }

  @doc """
  Renders a list of checklists as full-width panels.

  Each checklist is rendered with `checklist_panel/1` inside a semantic `<ul>`/`<li>`
  structure. Use this anywhere checklists need to be listed.
  """
  attr :id, :string, required: true
  attr :checklists, :list, required: true

  attr :preferences, :map,
    required: true,
    doc: "the owner's `UserPreferences`; passed through to each panel"

  attr :on_delete, :string,
    default: nil,
    doc: "phx event name to trigger checklist deletion; passed through to each panel"

  def checklist_list(assigns) do
    ~H"""
    <ul id={@id} role="list" class="flex flex-col gap-3">
      <.checklist_panel
        :for={checklist <- @checklists}
        checklist={checklist}
        preferences={@preferences}
        on_delete={@on_delete}
      />
    </ul>
    """
  end

  @doc """
  Renders a single checklist as a panel (`<li>`).

  Shows the checklist date and location prominently, an inline list of effort-related
  metadata, and highlighted counts of countable species, taxa and observations.
  Provides links to view, edit and (when present) the eBird checklist.
  """
  attr :checklist, :map, required: true

  attr :preferences, :map,
    required: true,
    doc: "the owner's `UserPreferences`, deciding which optional fields are shown"

  attr :on_delete, :string,
    default: nil,
    doc: "phx event name to trigger checklist deletion; when set, a delete control is rendered"

  def checklist_panel(assigns) do
    ~H"""
    <li
      id={"checklist-#{@checklist.id}"}
      class="group rounded-lg border border-stone-200 bg-white px-2.5 py-2.5 shadow-sm transition hover:shadow"
    >
      <%!-- On desktop: date, location (truncated) and counts share one flex row.
      On mobile: it stacks — date + location flow as inline text (the location
      wrapping onto a second line if needed) and the counts drop to their own
      line below. --%>
      <div class="sm:flex sm:flex-wrap sm:items-center sm:gap-x-3 sm:gap-y-1.5 text-[1.05rem]">
        <%!-- Date + location --%>
        <p class="leading-snug sm:flex sm:min-w-0 sm:flex-1 sm:items-center sm:gap-x-3 sm:leading-normal">
          <.link
            navigate={~p"/my/checklists/#{@checklist.id}"}
            class="font-semibold text-stone-900 underline decoration-forest-500 decoration-2 underline-offset-2 hover:decoration-forest-700 sm:shrink-0"
          >{format_date(@checklist.observ_date)}</.link>
          <.link
            navigate={~p"/my/checklists/#{@checklist.id}"}
            class="text-stone-600 no-underline hover:text-stone-900 sm:min-w-0 sm:flex-1 sm:truncate"
          >{Geo.Location.long_name(:private, @checklist.location)}</.link>
        </p>

        <%!-- Unresolved marker --%>
        <span
          :if={not @checklist.resolved}
          id={"checklist-#{@checklist.id}-unresolved"}
          title="This checklist is marked unresolved and may still need amending"
          class="mt-1.5 inline-flex shrink-0 items-center gap-1 rounded-md bg-red-50 px-1.5 py-0.5 text-sm font-medium text-red-700 ring-1 ring-red-200 ring-inset sm:mt-0"
        >
          <.icon name="hero-exclamation-triangle" class="h-4 w-4" /> Unresolved
        </span>

        <%!-- Counts: own line on mobile, inline on desktop --%>
        <ul class="mt-1.5 flex shrink-0 flex-wrap items-baseline gap-x-2.5 gap-y-1 tabular-nums sm:mt-0">
          <li :if={not is_nil(@checklist.species_count)} title="Countable species">
            <span class="text-lg font-bold text-forest-700">{@checklist.species_count}</span>
            <span class="text-xs text-stone-500">sp.</span>
            <span class="sr-only">countable species</span>
          </li>
          <li :if={not is_nil(@checklist.taxa_count)} title="Distinct taxa" class="text-stone-600">
            <span class="font-semibold">{@checklist.taxa_count}</span>
            <span class="text-xs text-stone-500">taxa</span>
          </li>
          <li
            :if={not is_nil(@checklist.observation_count)}
            title="Observations"
            class="text-stone-600"
          >
            <span class="font-semibold">{@checklist.observation_count}</span>
            <span class="text-xs text-stone-500">obs</span>
          </li>
        </ul>
      </div>

      <div class="mt-2.5 flex flex-col gap-x-3 gap-y-2 text-[0.95rem] text-stone-600 sm:flex-row sm:flex-wrap sm:items-center sm:gap-y-1">
        <%!-- Effort metadata --%>
        <ul class="flex flex-1 flex-wrap items-center gap-x-3 gap-y-1">
          <li>
            <.link
              navigate={~p"/my/checklists/#{@checklist.id}"}
              class="font-mono text-sm text-stone-400 no-underline hover:text-stone-600"
              title="Checklist ID"
            >
              #{@checklist.id}
            </.link>
          </li>
          <li>
            <.effort_badge
              effort_type={@checklist.effort_type}
              effort_name={@checklist.effort_name}
              class="text-sm"
            />
          </li>
          <li :if={@checklist.start_time} title="Start time" class="tabular-nums">
            <span class="sr-only">Start time:</span>
            {format_time(@checklist.start_time)}
          </li>
          <li :if={@checklist.duration_minutes} title="Duration" class="tabular-nums">
            <.icon name="hero-clock" class="h-3.5 w-3.5 -mt-0.5 inline-block text-stone-400" />
            <span class="sr-only">Duration:</span>
            {format_duration(@checklist.duration_minutes)}
          </li>
          <li :if={@checklist.distance_kms} title="Distance" class="tabular-nums">
            <.icon
              name="hero-arrows-right-left"
              class="h-3.5 w-3.5 -mt-0.5 inline-block text-stone-400"
            />
            <span class="sr-only">Distance:</span>
            {format_number(@checklist.distance_kms)} km
          </li>
          <li :if={@checklist.area_acres} title="Area" class="tabular-nums">
            <.icon
              name="hero-arrows-pointing-out"
              class="h-3.5 w-3.5 -mt-0.5 inline-block text-stone-400"
            />
            <span class="sr-only">Area:</span>
            {format_number(@checklist.area_acres)} acres
          </li>
          <li :if={present?(@checklist.observers)} title="Observers">
            <.icon name="hero-users" class="h-3.5 w-3.5 -mt-0.5 inline-block text-stone-400" />
            <span class="sr-only">Observers:</span>
            {@checklist.observers}
          </li>
          <li :if={@preferences.record_motorless and @checklist.motorless} title="Motorless">
            <span class="inline-flex items-center gap-1 rounded-md bg-forest-50 px-1.5 py-0.5 text-sm font-medium text-forest-600">
              <.icon name="car-slash" class="h-4 w-4" /> Motorless
            </span>
          </li>
        </ul>

        <%!-- Actions --%>
        <div class="flex shrink-0 items-center gap-4">
          <span :if={@checklist.ebird_id} class="inline-flex items-center gap-1">
            <.ebird_link ebird_id={@checklist.ebird_id} class="text-base" />
            <.ebird_completeness_badge
              :if={@preferences.record_ebird_complete}
              ebird_complete={@checklist.ebird_complete}
              short
            />
          </span>
          <.ebird_completeness_badge
            :if={@preferences.record_ebird_complete and is_nil(@checklist.ebird_id)}
            ebird_complete={@checklist.ebird_complete}
          />
          <.link
            navigate={~p"/my/checklists/#{@checklist.id}/edit"}
            class="inline-flex items-center gap-1 rounded-md border border-stone-300 bg-white px-2 py-0.5 text-sm font-medium text-stone-700 no-underline hover:border-forest-400 hover:text-forest-700"
          >
            <.icon name="hero-pencil-square" class="h-3.5 w-3.5" />
            Edit<span class="sr-only"> checklist #{@checklist.id}</span>
          </.link>
          <.delete_checklist_button :if={@on_delete} checklist={@checklist} on_delete={@on_delete} />
        </div>
      </div>

      <.checklist_observations
        :if={checklist_has_loaded_observations?(@checklist)}
        checklist={@checklist}
        preferences={@preferences}
      />
    </li>
    """
  end

  @doc """
  Renders a checklist's observations as a compact bottom section of its panel.

  Expects `@checklist.observations` to be a loaded list, each observation carrying a
  preloaded `:taxon` (and optionally `:species`). When the list is empty, a
  muted "No observations" line is shown instead.
  """
  attr :checklist, :map, required: true
  attr :preferences, :map, required: true, doc: "the owner's `UserPreferences`"

  def checklist_observations(assigns) do
    ~H"""
    <div class="mt-3 -mx-2.5 -mb-2.5 rounded-b-lg border-t-2 border-stone-200 bg-stone-50 px-3 py-2.5">
      <p :if={@checklist.observations == []} class="text-sm text-stone-400">
        No observations.
      </p>
      <ul
        :if={@checklist.observations != []}
        role="list"
        class="flex flex-col divide-y divide-stone-200/70 text-[0.95rem]"
      >
        <li
          :for={obs <- @checklist.observations}
          id={"checklist-#{@checklist.id}-obs-#{obs.id}"}
          class="flex items-baseline gap-x-2 py-1 first:pt-0 last:pb-0"
        >
          <span :if={present?(obs.quantity)} class="shrink-0 tabular-nums text-stone-500">
            {obs.quantity}
          </span>
          <span class="min-w-0 wrap-break-words">
            <.observation_taxon_name obs={obs} />
          </span>
          <.observation_flags obs={obs} preferences={@preferences} />
          <span class="ml-auto shrink-0 pl-2 font-mono text-xs text-stone-400" title="Observation ID">
            #{obs.id}
          </span>
        </li>
      </ul>
    </div>
    """
  end

  attr :obs, :map, required: true

  defp observation_taxon_name(%{obs: %{taxon: nil}} = assigns) do
    ~H"""
    <.unknown_taxon key={@obs.taxon_key} />
    """
  end

  defp observation_taxon_name(assigns) do
    ~H"""
    <span>
      <span class="font-medium text-stone-800">{@obs.taxon.name_en}</span>
      <i class="text-stone-400">{@obs.taxon.name_sci}</i>
    </span>
    """
  end

  # Observations are an Ecto association: unloaded it is a %NotLoaded{}, loaded
  # it is a list. Only render the section when an actual list is present.
  defp checklist_has_loaded_observations?(%{observations: obs}) when is_list(obs), do: true
  defp checklist_has_loaded_observations?(_checklist), do: false

  @doc """
  Heard-only and hidden markers for an observation.
  """
  attr :obs, :map, required: true
  attr :preferences, :map, required: true, doc: "the owner's `UserPreferences`"

  def observation_flags(assigns) do
    ~H"""
    <span
      :if={@preferences.record_heard_only and @obs.voice}
      title="Heard only"
      class="inline-flex shrink-0 items-center rounded-full bg-teal-100 p-1 text-teal-700 ring-1 ring-inset ring-teal-300"
    >
      <.icon name="hero-musical-note-solid" class="h-4 w-4" />
      <span class="sr-only">Heard only</span>
    </span>
    <span
      :if={@obs.hidden}
      title="Hidden"
      class="inline-flex shrink-0 items-center rounded-full bg-red-100 p-1 text-red-600 ring-1 ring-inset ring-red-300"
    >
      <.icon name="hero-eye-slash-solid" class="h-4 w-4" />
      <span class="sr-only">Hidden</span>
    </span>
    """
  end

  @doc """
  A taxon key that resolves to no taxon.
  """
  attr :key, :string, required: true

  def unknown_taxon(assigns) do
    ~H"""
    <span class="text-stone-500">
      Unknown taxon <code class="font-mono text-sm">{@key}</code>
    </span>
    """
  end

  @doc """
  Renders the checklist delete control.

  When the checklist can be deleted, renders a clearly red-outlined trash button that
  triggers the `on_delete` event (with a confirmation). When it cannot (it still
  has observations), renders an inert, plainly-disabled placeholder carrying none
  of the action wiring (`phx-click`, `data-confirm`, …).
  """
  attr :checklist, :map, required: true
  attr :on_delete, :string, required: true

  def delete_checklist_button(%{checklist: checklist} = assigns) do
    assigns = assign(assigns, :deletable, checklist_deletable?(checklist))

    ~H"""
    <button
      :if={@deletable}
      type="button"
      id={"delete-checklist-#{@checklist.id}"}
      phx-click={@on_delete}
      phx-value-id={@checklist.id}
      data-confirm={"Delete checklist ##{@checklist.id}? This cannot be undone."}
      title="Delete checklist"
      aria-label={"Delete checklist ##{@checklist.id}"}
      class="inline-flex cursor-pointer items-center rounded-md border border-red-400 bg-white p-1 text-red-600 hover:border-red-500 hover:bg-red-50 hover:text-red-700"
    >
      <.icon name="hero-trash" class="h-3.5 w-3.5" />
    </button>
    <span
      :if={!@deletable}
      id={"delete-checklist-#{@checklist.id}"}
      title="Checklists with observations cannot be deleted"
      class="inline-flex cursor-not-allowed items-center rounded-md border border-stone-200 bg-white p-1 text-stone-300"
    >
      <.icon name="hero-trash" class="h-3.5 w-3.5" />
    </span>
    """
  end

  @doc """
  Renders the effort type of a checklist as a coloured badge.

  Renders nothing when `effort_type` is `nil`. `effort_name` supplies the hover
  title for the `OTHER` type.
  """
  attr :effort_type, :string, default: nil
  attr :effort_name, :string, default: nil
  attr :class, :string, default: nil

  def effort_badge(%{effort_type: nil} = assigns), do: ~H""

  def effort_badge(assigns) do
    ~H"""
    <span
      title={effort_badge_title(@effort_type, @effort_name)}
      class={[
        "inline-flex items-center rounded-md px-2 py-0.5 font-medium ring-1 ring-inset",
        effort_badge_class(@effort_type),
        @class
      ]}
    >
      {effort_badge_text(@effort_type)}
    </span>
    """
  end

  @doc """
  Renders a link to a checklist's eBird checklist (opens in a new tab).
  """
  attr :ebird_id, :string, required: true
  attr :class, :string, default: nil

  def ebird_link(assigns) do
    ~H"""
    <.link
      href={ebird_checklist_url(@ebird_id)}
      target="_blank"
      rel="noopener"
      title="eBird checklist"
      class={[
        "inline-block border-b-2 border-transparent no-underline hover:border-forest-500",
        @class
      ]}
    >
      <.ebird_wordmark /><span class="sr-only"> checklist (opens in new tab)</span>
    </.link>
    """
  end

  @doc """
  Renders a panel linking to a checklist's eBird checklist.

  The whole panel is the link and shows the eBird wordmark, the checklist id and,
  when `ebird_complete` is set, a badge indicating whether the checklist is
  complete. A `nil` `ebird_complete` renders no badge.
  """
  attr :ebird_id, :string, required: true
  attr :ebird_complete, :boolean, default: nil
  attr :class, :string, default: nil

  def ebird_panel(assigns) do
    ~H"""
    <.link
      href={ebird_checklist_url(@ebird_id)}
      target="_blank"
      rel="noopener"
      title="eBird checklist"
      class={[
        "group inline-flex items-center gap-3 rounded-lg border border-stone-200 bg-white px-4 py-2 no-underline hover:border-forest-500 hover:bg-stone-50",
        @class
      ]}
    >
      <.ebird_wordmark class="text-lg" />
      <span class="font-mono text-sm text-stone-600">{@ebird_id}</span>
      <.ebird_completeness_badge ebird_complete={@ebird_complete} />
      <span class="sr-only"> (opens in new tab)</span>
    </.link>
    """
  end

  @doc """
  Renders a badge indicating whether an eBird checklist is complete.

  Renders nothing when `ebird_complete` is `nil`. With `short`, shows only the
  first letter (no icon) while keeping the same styling.
  """
  attr :ebird_complete, :boolean, default: nil
  attr :short, :boolean, default: false

  def ebird_completeness_badge(assigns) do
    ~H"""
    <span
      :if={@ebird_complete == true}
      title="eBird checklist complete"
      class={[
        "inline-flex items-center rounded-md text-xs font-medium ring-1 ring-inset bg-forest-100 text-forest-800 ring-forest-200",
        if(@short, do: "justify-center px-1.5 py-0.5", else: "gap-1 px-2 py-0.5")
      ]}
    >
      <%= if @short do %>
        C<span class="sr-only">omplete</span>
      <% else %>
        <.icon name="hero-check-circle" class="h-4 w-4" /> Complete
      <% end %>
    </span>
    <span
      :if={@ebird_complete == false}
      title="eBird checklist incomplete"
      class={[
        "inline-flex items-center rounded-md text-xs font-medium ring-1 ring-inset bg-stone-100 text-stone-600 ring-stone-200",
        if(@short, do: "justify-center px-1.5 py-0.5", else: "gap-1 px-2 py-0.5")
      ]}
    >
      <%= if @short do %>
        I<span class="sr-only">ncomplete</span>
      <% else %>
        <.icon name="hero-minus-circle" class="h-4 w-4" /> Incomplete
      <% end %>
    </span>
    """
  end

  @doc """
  Renders the eBird wordmark as text: a green lowercase "e" and a dark "Bird".

  Inherits its size from the surrounding text; pass extra classes via `class`.
  """
  attr :class, :string, default: nil

  def ebird_wordmark(assigns) do
    ~H"""
    <span class={["font-bold tracking-tight", @class]}>
      <span class="text-forest-600">e</span><span class="text-stone-800">Bird</span>
    </span>
    """
  end

  defp ebird_checklist_url(ebird_id) do
    @ebird_checklist_base <> ebird_id
  end

  defp checklist_deletable?(checklist), do: Kjogvi.Birding.checklist_deletable?(checklist)

  @doc "Human-readable label for a checklist's effort type."
  def effort_label(type) do
    Map.get(@effort_labels, type, type)
  end

  defp effort_badge_class(type) do
    Map.get(@effort_badge_classes, type, "bg-stone-100 text-stone-600 ring-stone-200")
  end

  # Badge face: an abbreviation for NFC, the bare token for OTHER, the label otherwise.
  defp effort_badge_text("NOCTURNAL_FLIGHT_CALL"), do: "NFC"
  defp effort_badge_text("OTHER"), do: "OTHER"
  defp effort_badge_text(type), do: effort_label(type)

  # Hover title: OTHER names the free-text effort, everything else names its type label.
  defp effort_badge_title("OTHER", effort_name) when is_binary(effort_name),
    do: "Effort type: #{effort_name}"

  defp effort_badge_title(type, _effort_name), do: "Effort type: #{effort_label(type)}"

  @doc "Formats a duration in minutes as a human-readable string, e.g. `1 h 35 min`."
  def format_duration(minutes) when minutes >= 60 do
    hours = div(minutes, 60)
    rest = rem(minutes, 60)

    if rest == 0 do
      "#{hours} h"
    else
      "#{hours} h #{rest} min"
    end
  end

  def format_duration(minutes), do: "#{minutes} min"

  @doc "Formats a number, dropping a trailing `.0` so whole numbers read cleanly."
  def format_number(number) do
    rounded = Float.round(number * 1.0, 2)

    if rounded == Float.round(rounded, 0) do
      rounded |> trunc() |> Integer.to_string()
    else
      :erlang.float_to_binary(rounded, [:short])
    end
  end

  # Species and taxon links are plain `<a>`s with a constant class: a dynamic class, as
  # any attribute of `<.link>` is, would be resent for every row of a long list.
  attr :species, Species, required: true

  def species_link(assigns) do
    ~H"""
    <span class="species_link" phx-no-format>
      <a
        phx-no-format
        href={~p"/species/#{@species}"}
        class="text-[1.05rem] font-semibold text-forest-500 underline decoration-forest-200 hover:decoration-forest-500 hover:bg-forest-100 rounded-sm px-1 -mx-1 underline-offset-2 transition"
      ><%= @species.name_en %></a> <i class="whitespace-nowrap text-[0.93rem] text-stone-400">{@species.name_sci}</i></span>
    """
  end

  attr :species, Species, required: true

  def species_link_name_only(assigns) do
    ~H"""
    <span class="species_link" phx-no-format>
      <a
        phx-no-format
        href={~p"/species/#{@species}"}
        class="font-semibold text-forest-500 underline decoration-forest-200 hover:decoration-forest-500 hover:bg-forest-100 rounded-sm px-1 -mx-1 underline-offset-2 transition"
      ><%= @species.name_en %></a></span>
    """
  end

  @doc """
  Link to the user's own page for a taxon (with its `book` loaded), followed by
  the scientific name and, unless it is a species, the category. Taxa that
  don't roll up to a species (spuhs, slashes, hybrids…) aren't bold.
  """
  attr :taxon, Taxon, required: true

  def my_taxon_link(assigns) do
    assigns = assign(assigns, :countable, not is_nil(Taxon.species(assigns.taxon)))

    ~H"""
    <span class="my_taxon_link" phx-no-format>
      <a
        phx-no-format
        href={TaxonPath.my_taxon_path(@taxon)}
        data-countable={@countable}
        class="data-countable:font-semibold text-[1.05rem] text-taxon underline decoration-taxon/30 hover:decoration-taxon hover:bg-orange-50 rounded-sm px-1 -mx-1 underline-offset-2 transition"
      ><%= @taxon.name_en %></a> <i class="whitespace-nowrap text-[0.93rem] text-stone-400">{@taxon.name_sci}</i></span>
    <.taxon_category taxon={@taxon} />
    """
  end

  @doc """
  The taxon's category in brackets, unless it is a species.
  """
  attr :taxon, Taxon, required: true
  attr :class, :any, default: "text-xs text-stone-500"

  def taxon_category(assigns) do
    ~H"""
    <span :if={@taxon.category != "species"} class={@class}>({@taxon.category})</span>
    """
  end

  attr :key, :string, required: true
  attr :target, :string, default: nil

  def taxon_code_link(assigns) do
    ~H"""
    <.link href={taxon_url(@key)} target={@target} class="font-mono">
      {@key}
    </.link>
    """
  end

  def taxon_url(key) do
    {book, version, slug} = Taxon.dismantle_key(key)

    ~p"/admin/taxonomy/#{book}/#{version}/#{slug}"
  end
end
