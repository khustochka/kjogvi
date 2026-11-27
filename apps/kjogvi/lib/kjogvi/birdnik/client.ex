defmodule Kjogvi.Birdnik.Client do
  @moduledoc """
  HTTP client for Birdnik. Birdnik acknowledges each request with `202` and
  pushes the result to the given callback URL later.

  Configured under `config :kjogvi, Kjogvi.Birdnik` (`:url`, `:token`, and
  `:req_options` for tests).
  """

  def request_preload(callback_url) do
    post("/preloads", %{callback_url: callback_url})
  end

  def request_fetch(external_ids, callback_url) do
    post("/fetches", %{external_ids: external_ids, callback_url: callback_url})
  end

  defp post(path, body) do
    with {:ok, req} <- new() do
      case Req.post(req, url: path, json: body) do
        {:ok, %Req.Response{status: status}} when status in 200..299 ->
          :ok

        {:ok, %Req.Response{status: status}} ->
          {:error, "Birdnik responded with #{status}."}

        {:error, exception} ->
          {:error, "Birdnik is unreachable: #{Exception.message(exception)}"}
      end
    end
  end

  defp new do
    config = Application.get_env(:kjogvi, Kjogvi.Birdnik, [])

    case config[:url] do
      url when is_binary(url) and url != "" ->
        {:ok,
         Req.new(
           [
             base_url: url,
             auth: {:bearer, config[:token]},
             retry: false,
             connect_options: [timeout: 5_000],
             receive_timeout: 10_000
           ] ++ Keyword.get(config, :req_options, [])
         )}

      _ ->
        {:error, "Birdnik is not configured."}
    end
  end
end
