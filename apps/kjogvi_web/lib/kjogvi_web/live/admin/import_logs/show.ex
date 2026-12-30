defmodule KjogviWeb.Live.Admin.ImportLogs.Show do
  @moduledoc """
  One import run for admin review: who ran it and how it ended, a download
  link for the source upload while it is still stored, and the recorded
  failed rows with their raw data, paginated.
  """

  use KjogviWeb, :live_view

  alias Kjogvi.Imports
  alias Kjogvi.Util.Presence

  @errors_per_page 25

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(%{"id" => id} = params, _uri, socket) do
    import_log = Imports.get_import_log!(id)
    page = page_number(params)

    {errors, meta} =
      Imports.paginate_import_errors(import_log.id, %{page: page, page_size: @errors_per_page})

    {:noreply,
     socket
     |> assign(:page_title, "Import Log ##{import_log.id}")
     |> assign(:import_log, import_log)
     |> assign(:retryable, Imports.retryable?(import_log))
     |> assign(:errors, errors)
     |> assign(:errors_meta, meta)}
  end

  @impl true
  def handle_event("retry", _params, %{assigns: %{import_log: import_log}} = socket) do
    case Imports.retry_import(import_log.id) do
      {:ok, retry} ->
        {:noreply,
         socket
         |> put_flash(:info, "Retry started.")
         |> push_navigate(to: ~p"/admin/import_logs/#{retry}")}

      {:error, :already_running} ->
        {:noreply, put_flash(socket, :error, "An import for this user is already running.")}

      {:error, :not_retryable} ->
        {:noreply, put_flash(socket, :error, "This run can no longer be retried.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <div class="flex flex-wrap items-center justify-between gap-4">
          <.h1 class="mb-0!">Import Log #{@import_log.id}</.h1>
          <.button
            :if={@retryable}
            type="button"
            id="retry-import"
            phx-click="retry"
            data-confirm="Re-run this import? eBird data is the source of truth, so any local edits to its checklists will be overwritten."
          >
            Retry
          </.button>
        </div>

        <dl id="import-log-facts" class="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm">
          <dt class="text-stone-500">User</dt>
          <dd>{@import_log.user.nickname}</dd>
          <dt class="text-stone-500">Source</dt>
          <dd>{Kjogvi.Types.ImportSource.label(@import_log.source)}</dd>
          <dt class="text-stone-500">Status</dt>
          <dd><.import_status_badge status={@import_log.status} /></dd>
          <dt class="text-stone-500">Enqueued</dt>
          <dd><.import_time at={@import_log.inserted_at} /></dd>
          <dt :if={@import_log.started_at} class="text-stone-500">Started</dt>
          <dd :if={@import_log.started_at}><.import_time at={@import_log.started_at} /></dd>
          <dt :if={@import_log.finished_at} class="text-stone-500">Finished</dt>
          <dd :if={@import_log.finished_at}><.import_time at={@import_log.finished_at} /></dd>
          <dt :if={@import_log.retried_from_id} class="text-stone-500">Retry of</dt>
          <dd :if={@import_log.retried_from_id}>
            <.link navigate={~p"/admin/import_logs/#{@import_log.retried_from_id}"}>
              Run #{@import_log.retried_from_id}
            </.link>
          </dd>
          <dt :if={import_details(@import_log)} class="text-stone-500">Outcome</dt>
          <dd :if={import_details(@import_log)} class="whitespace-pre-wrap">
            {import_details(@import_log)}
          </dd>
          <dt :if={@import_log.upload_key} class="text-stone-500">Source file</dt>
          <dd :if={@import_log.upload_key}>
            <.link href={~p"/admin/import_logs/#{@import_log}/upload"}>Download</.link>
          </dd>
        </dl>

        <p :if={@import_log.summary["errors_truncated"]} class="text-sm text-amber-700">
          The recorded rows were capped; the retained source file is the complete record.
        </p>

        <section id="import-errors">
          <.h2>Failed Rows</.h2>

          <p :if={@errors_meta.total_count == 0} class="text-sm text-stone-500">
            No failed rows recorded for this run.
          </p>

          <ul :if={@errors != []} class="space-y-4">
            <li
              :for={error <- @errors}
              id={"import-error-#{error.id}"}
              class="border border-stone-200 rounded-lg p-4"
            >
              <div class="flex flex-wrap items-baseline gap-x-3 gap-y-1">
                <span class="text-xs font-medium rounded-full px-2 py-0.5 bg-stone-100 text-stone-600">
                  {category_label(error.category)}
                </span>
                <span :if={error.submission_id} class="font-mono text-sm">{error.submission_id}</span>
              </div>
              <pre
                :if={error.error}
                class="mt-2 text-sm text-rose-700 whitespace-pre-wrap"
              >{error.error}</pre>
              <% {shared, cols} = layout(error) %>
              <% problems = problem_fields(error.category) %>
              <dl
                :if={shared != []}
                id={"import-error-#{error.id}-fields"}
                class="mt-3 grid grid-cols-[repeat(auto-fill,minmax(9rem,1fr))] gap-x-4 gap-y-2 text-xs"
              >
                <div :for={{key, value} <- shared} data-problem={key in problems}>
                  <dt class="text-stone-500">
                    {key}<.problem_marker :if={key in problems} />
                  </dt>
                  <dd class={["break-words", key in problems && "text-rose-700"]}>{value}</dd>
                </div>
              </dl>
              <div :if={cols != []} class="mt-3 overflow-x-auto">
                <table id={"import-error-#{error.id}-rows"} class="min-w-full text-left text-xs">
                  <thead>
                    <tr>
                      <th
                        :for={col <- cols}
                        class="px-2 py-1 font-semibold"
                        data-problem={col in problems}
                      >
                        {col}<.problem_marker :if={col in problems} />
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr :for={row <- error.rows} class="border-t border-stone-100 align-top">
                      <td
                        :for={col <- cols}
                        class={["px-2 py-1", col in problems && "text-rose-700"]}
                      >
                        {row[col]}
                      </td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </li>
          </ul>

          <.pagination
            id="import-errors-pagination"
            meta={@errors_meta}
            path={paginated_errors_path(@import_log)}
            class="mt-6"
            anchor="import-errors"
          />
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp problem_marker(assigns) do
    ~H"""
    <.icon name="hero-exclamation-circle-solid" class="ml-1 size-3.5 align-text-bottom text-rose-600" /><span class="sr-only"> (problem)</span>
    """
  end

  # The row fields that caused each category of error; `:failed` is a changeset
  # rejection whose cause is in the error message instead.
  defp problem_fields(:invalid), do: ["Submission ID"]
  defp problem_fields(:unmapped), do: ["State/Province", "Location ID"]
  defp problem_fields(:unresolved_taxa), do: ["Scientific Name"]
  defp problem_fields(:failed), do: []

  defp category_label(:invalid), do: "Invalid submission"
  defp category_label(:unmapped), do: "Location unmapped"
  defp category_label(:failed), do: "Checklist rejected"
  defp category_label(:unresolved_taxa), do: "Unresolved taxa"

  # eBird CSV columns describing the observation rather than its checklist,
  # in display order; they always go to the per-row table.
  @observation_columns [
    "Common Name",
    "Scientific Name",
    "Count",
    "Breeding Code",
    "Observation Details",
    "ML Catalog Numbers",
    "Taxonomic Order"
  ]

  # Checklist columns shown first among the shared fields.
  @leading_shared_columns [
    "Date",
    "Time",
    "Location",
    "Location ID",
    "State/Province",
    "County",
    "Protocol"
  ]

  # Splits an error's rows into `{shared, table_columns}`. Fields with one value
  # across every row (the checklist's) are listed once as `{key, value}`; the
  # rest, plus the observation columns, form the table. Blank fields (unless
  # they are the error's problem fields), and the submission ID already shown
  # in the header, are dropped. Rows are JSONB
  # maps, so the CSV's column order is lost and is rebuilt here.
  defp layout(%{rows: rows, submission_id: submission_id, category: category}) do
    problems = problem_fields(category)

    keys =
      rows
      |> Enum.flat_map(&Map.keys/1)
      |> Enum.concat(problems)
      |> Enum.uniq()
      |> Enum.reject(fn key ->
        (key == "Submission ID" and submission_id != nil) or
          (key not in problems and Enum.all?(rows, &Presence.blank?(&1[key])))
      end)

    {table_keys, shared_keys} =
      Enum.split_with(keys, fn key ->
        key in @observation_columns or
          rows |> Enum.map(&(&1[key] || "")) |> Enum.uniq() |> length() > 1
      end)

    shared =
      shared_keys
      |> Enum.sort_by(&column_rank(&1, @leading_shared_columns))
      |> Enum.map(&{&1, hd(rows)[&1]})

    {shared, Enum.sort_by(table_keys, &column_rank(&1, @observation_columns))}
  end

  defp column_rank(key, leading) do
    {Enum.find_index(leading, &(&1 == key)) || length(leading), key}
  end

  defp paginated_errors_path(import_log) do
    fn
      1 -> ~p"/admin/import_logs/#{import_log}"
      page -> ~p"/admin/import_logs/#{import_log}?#{[page: page]}"
    end
  end
end
