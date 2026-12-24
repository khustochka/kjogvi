defmodule Kjogvi.Jobs.Bootstrap do
  @moduledoc """
  Seeds a fresh installation in one exclusive run: imports the default taxonomy
  (`Kjogvi.Settings.default_taxonomy_importer/0`), then restores common
  locations, then eBird locations.

  The order is required, not incidental: the eBird snapshot's `location_id`
  links point at common location ids, so common locations must land first.
  Running the steps inside a single `perform/1` — rather than chaining three
  jobs — is what guarantees it, and lets a failed step abort the rest.

  Steps are idempotent: an already-imported taxonomy is skipped, and both
  restores upsert.
  """

  use Kjogvi.Jobs.Runtime.ExclusiveWorker, queue: :imports

  alias Kjogvi.Geo
  alias Kjogvi.Jobs
  alias Kjogvi.Settings

  @task_key :bootstrap

  @doc """
  The task key the bootstrap's status and lifecycle events are published under.
  """
  def task_key, do: @task_key

  @impl Kjogvi.Jobs.Runtime.ExclusiveWorker
  def pubsub_key(_job), do: @task_key

  @impl Kjogvi.Jobs.Runtime.ExclusiveWorker
  def start_message(_job), do: "Bootstrapping taxonomy and locations..."

  # Taxonomy imports stream a large source file; the default 5 minutes is not
  # enough for all three steps.
  @impl Oban.Worker
  def timeout(_job), do: :timer.minutes(30)

  @impl Oban.Worker
  def perform(%Oban.Job{} = job) do
    with :ok <- import_taxonomy(job),
         :ok <- restore(job, :common_locations, "common locations"),
         :ok <- restore(job, :ebird_locations, "eBird locations") do
      {:ok, :bootstrapped}
    else
      {:error, reason} = error ->
        Jobs.record_failure(job, error_message(reason))
        error
    end
  end

  @doc """
  A short explanation of a failure reason, from either the lifecycle broadcast
  or `Kjogvi.Jobs.status/2`. Unrecognized reasons are not dumped: the full error
  is on the Oban job.
  """
  def error_message(%{message: message}) when is_binary(message), do: message
  def error_message(:timeout), do: "timed out."

  def error_message({:taxonomy_import_failed, reason}) when is_binary(reason),
    do: "taxonomy import: #{reason}"

  def error_message({:taxonomy_import_failed, _reason}),
    do: "taxonomy import: #{unexpected_error()}"

  def error_message({:common_locations, reason}),
    do: "common locations: #{restore_error(reason)}"

  def error_message({:ebird_locations, reason}),
    do: "eBird locations: #{restore_error(reason)}"

  def error_message(_reason), do: unexpected_error()

  defp restore_error(:missing_credentials) do
    "no AWS access to the location datasets. " <>
      "Set KJOGVI_DATASETS_ACCESS_KEY_ID and KJOGVI_DATASETS_SECRET_ACCESS_KEY."
  end

  defp restore_error(:access_denied) do
    "AWS denied access to the location datasets. " <>
      "Check the KJOGVI_DATASETS_* credentials and bucket permissions."
  end

  defp restore_error(:not_configured) do
    "location datasets storage is not configured. Set KJOGVI_DATASETS_BUCKET."
  end

  defp restore_error(:enoent), do: "no snapshot found."
  defp restore_error({:http_error, 404, _response}), do: "no snapshot found."

  defp restore_error({:http_error, 301, _response}),
    do: "wrong AWS region for the datasets bucket. Check KJOGVI_DATASETS_REGION."

  defp restore_error({:http_error, status, _response}), do: "S3 returned HTTP #{status}."

  defp restore_error({:user_owned_id_collision, ids}),
    do: "ids already taken by user-owned locations: #{Enum.join(ids, ", ")}."

  defp restore_error(_reason), do: unexpected_error()

  defp unexpected_error, do: "unexpected error, see the job in the Oban dashboard for details."

  defp import_taxonomy(job) do
    importer = Settings.default_taxonomy_importer()
    Jobs.progress(job, %{message: "Importing #{importer.name()} taxonomy..."})

    # `process_import/1` raises on an existing book unless forced; skipping keeps
    # the bootstrap re-runnable without deleting taxa that are already there.
    if Ornitho.Finder.Book.exists?(importer.slug(), importer.version()) do
      :ok
    else
      case importer.process_import() do
        {:ok, _taxa_count} -> :ok
        {:error, reason} -> {:error, {:taxonomy_import_failed, reason}}
      end
    end
  end

  defp restore(job, dataset, label) do
    Jobs.progress(job, %{message: "Restoring #{label}..."})

    case Geo.Restore.run(dataset) do
      {:ok, _count} -> :ok
      {:error, reason} -> {:error, {dataset, reason}}
    end
  end
end
