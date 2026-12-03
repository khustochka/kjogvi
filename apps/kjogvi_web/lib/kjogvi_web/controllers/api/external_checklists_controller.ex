defmodule KjogviWeb.Api.ExternalChecklistsController do
  @moduledoc """
  Receives results pushed by Birdnik: preloaded external checklists and
  fetched checklists. See `Kjogvi.Birdnik`.
  """

  use KjogviWeb, :controller

  alias Kjogvi.Accounts
  alias Kjogvi.Birdnik

  def preload(conn, %{"user_id" => user_id} = params) do
    user = Accounts.get_user!(user_id)

    case params do
      %{"error" => error} when is_binary(error) and error != "" ->
        Birdnik.preload_failed(user, error)
        json(conn, %{})

      %{"checklists" => rows} when is_list(rows) ->
        case Birdnik.apply_preload(user, rows) do
          {:ok, count} ->
            json(conn, %{upserted: count})

          {:error, message} ->
            conn |> put_status(:unprocessable_entity) |> json(%{error: message})
        end

      _ ->
        conn |> put_status(:bad_request) |> json(%{error: "checklists or error is required"})
    end
  end

  def checklist(conn, %{"user_id" => user_id, "external_id" => external_id} = params)
      when is_binary(external_id) do
    user = Accounts.get_user!(user_id)

    case fetch_result(params) do
      nil ->
        conn |> put_status(:bad_request) |> json(%{error: "checklist or error is required"})

      result ->
        respond_import(conn, Birdnik.import_checklist(user, external_id, result))
    end
  end

  def checklist(conn, _params) do
    conn |> put_status(:bad_request) |> json(%{error: "external_id is required"})
  end

  defp fetch_result(%{"error" => error}) when is_binary(error) and error != "",
    do: {:error, error}

  defp fetch_result(%{"checklist" => data}) when is_map(data), do: {:ok, data}
  defp fetch_result(_params), do: nil

  # A repeated delivery of an imported checklist (Birdnik retrying after a lost
  # response) is answered as a success, so Birdnik still edits it on eBird.
  defp respond_import(conn, {:ok, _checklist}), do: json(conn, %{status: "imported"})
  defp respond_import(conn, {:error, :already_imported}), do: json(conn, %{status: "imported"})

  defp respond_import(conn, {:error, {:failed, message}}) do
    conn |> put_status(:unprocessable_entity) |> json(%{status: "failed", error: message})
  end

  defp respond_import(conn, {:error, :not_found}) do
    conn |> put_status(:not_found) |> json(%{error: "unknown checklist"})
  end
end
