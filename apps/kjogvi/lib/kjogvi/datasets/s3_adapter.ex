defmodule Kjogvi.Datasets.S3Adapter do
  @moduledoc """
  Stores dataset snapshots on S3 (`:bucket`, `:region`). Keys are fixed —
  snapshot history comes from bucket versioning, not timestamped keys.

  Wired only in production (`runtime.exs`), via the `KJOGVI_DATASETS_*` env
  vars.

  Access problems come back as `{:error, :missing_credentials}` (none could be
  resolved) or `{:error, :access_denied}` (S3 rejected them).
  """

  @behaviour Kjogvi.Datasets.Adapter

  @impl true
  def configured?(config) do
    config[:bucket] not in [nil, ""]
  end

  @impl true
  def write(config, key, content) do
    bucket!(config)
    |> ExAws.S3.put_object(key, IO.iodata_to_binary(content))
    |> request(config)
    |> case do
      {:ok, _} -> :ok
      {:error, _} = error -> error
    end
  end

  @impl true
  def read(config, key) do
    bucket!(config)
    |> ExAws.S3.get_object(key)
    |> request(config)
    |> case do
      {:ok, %{body: body}} -> {:ok, body}
      {:error, _} = error -> error
    end
  end

  @impl true
  def last_modified(config, key) do
    bucket!(config)
    |> ExAws.S3.head_object(key)
    |> request(config)
    |> case do
      {:ok, %{headers: headers}} -> last_modified_header(headers)
      {:error, _} = error -> error
    end
  end

  defp last_modified_header(headers) do
    case Enum.find(headers, fn {name, _} -> String.downcase(name) == "last-modified" end) do
      {_, value} -> parse_http_date(value)
      nil -> {:error, :no_last_modified_header}
    end
  end

  @months %{
    "Jan" => 1,
    "Feb" => 2,
    "Mar" => 3,
    "Apr" => 4,
    "May" => 5,
    "Jun" => 6,
    "Jul" => 7,
    "Aug" => 8,
    "Sep" => 9,
    "Oct" => 10,
    "Nov" => 11,
    "Dec" => 12
  }

  @doc false
  # RFC 7231 HTTP date, e.g. "Wed, 12 Oct 2009 17:50:00 GMT".
  def parse_http_date(value) do
    with [_weekday, day, month_name, year, time, "GMT"] <- String.split(value, [", ", " "]),
         {:ok, month} <- Map.fetch(@months, month_name),
         {day, ""} <- Integer.parse(day),
         {year, ""} <- Integer.parse(year),
         {:ok, time} <- Time.from_iso8601(time),
         {:ok, date} <- Date.new(year, month, day) do
      DateTime.new(date, time, "Etc/UTC")
    else
      _ -> {:error, {:invalid_http_date, value}}
    end
  end

  defp request(operation, config) do
    overrides = request_overrides(config)

    if credentials?(overrides) do
      case ExAws.request(operation, overrides) do
        {:error, {:http_error, status, _response}} when status in [401, 403] ->
          {:error, :access_denied}

        result ->
          result
      end
    else
      {:error, :missing_credentials}
    end
  end

  # When no source in its chain has credentials, ex_aws raises or crashes its
  # auth cache process (e.g. on unreachable EC2 metadata) instead of returning
  # an error.
  defp credentials?(overrides) do
    config = ExAws.Config.new(:s3, overrides)

    Enum.all?([:access_key_id, :secret_access_key], &(config[&1] not in [nil, ""]))
  rescue
    _error -> false
  catch
    :exit, _reason -> false
  end

  # Absent settings are omitted so ex_aws falls back to the global config chain
  # (the image storage profile / instance role).
  defp request_overrides(config) do
    config
    |> Keyword.take([:region, :access_key_id, :secret_access_key])
    |> Enum.reject(fn {_key, value} -> value in [nil, ""] end)
  end

  defp bucket!(config) do
    Keyword.fetch!(config, :bucket)
  end
end
