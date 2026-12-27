defmodule KjogviWeb.Live.Lifelist.Params do
  @moduledoc """
  Normalizing parameters for Lifelist controller.
  """

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.UserPreferences
  alias Kjogvi.Birding
  alias Kjogvi.Scope

  @months Enum.map(1..12, &Integer.to_string/1)

  def to_filter(scope, params) do
    Enum.reduce(params, {:ok, []}, fn el, acc ->
      add_param(acc, el, scope)
    end)
    |> case do
      {:ok, result} ->
        Birding.Lifelist.Filter.discombo(result)

      err ->
        err
    end
  end

  @doc """
  Preferences of the lifelist's owner. Filters by a field the owner doesn't
  record are unavailable, and their params are ignored.

  An aggregate lifelist has no heard-only filter: some users don't record it, so
  an unmarked observation doesn't mean the bird was seen.
  """
  def preferences(scope) do
    case Scope.subject_user(scope) do
      nil -> %{UserPreferences.default() | record_heard_only: false}
      user -> Accounts.get_user_preferences(user)
    end
  end

  defp add_param(acc, {"year_or_location", year_or_location}, scope) do
    if year_or_location =~ ~r/\A\d+\Z/ do
      add_param(acc, {"year", year_or_location}, scope)
    else
      add_param(acc, {"location", year_or_location}, scope)
    end
  end

  defp add_param(acc, {"location", location_slug}, scope) do
    case Kjogvi.Geo.location_by_slug_scope(scope, location_slug) do
      nil ->
        add_error(acc, "Invalid location.")

      location ->
        add_success(acc, {:location, location})
    end
  end

  defp add_param(acc, {"year", year}, _scope) do
    if year =~ valid_year_regex() do
      add_success(acc, {:year, String.to_integer(year)})
    else
      add_error(acc, "Invalid year value.")
    end
  end

  defp add_param(acc, {"month", month}, _scope) do
    if month in @months do
      add_success(acc, {:month, String.to_integer(month)})
    else
      add_error(acc, "Invalid month value.")
    end
  end

  defp add_param(acc, {"motorless", motorless}, scope) do
    if motorless == "true" and preferences(scope).record_motorless do
      add_success(acc, {:motorless, true})
    else
      acc
    end
  end

  defp add_param(acc, {"exclude_heard_only", exclude_heard_only}, scope) do
    if exclude_heard_only == "true" and preferences(scope).record_heard_only do
      add_success(acc, {:exclude_heard_only, true})
    else
      acc
    end
  end

  defp add_param(acc, {"species_only", species_only}, _scope) do
    if species_only == "true" do
      add_success(acc, {:species_only, true})
    else
      acc
    end
  end

  defp add_param(acc, {"sort", sort}, _scope) do
    case sort do
      "taxonomy" -> add_success(acc, {:sort, :taxonomy})
      "date" -> acc
      # Ignore wrong sort param, do not fail, use default
      _ -> acc
    end
  end

  defp add_param(acc, {_, _}, _scope) do
    acc
  end

  def add_success({:ok, acc}, new_element) do
    {:ok, [new_element | acc]}
  end

  def add_success({:error, _} = error, _new) do
    error
  end

  def add_error({:ok, _}, text) do
    {:error, [text]}
  end

  def add_error({:error, errors}, text) do
    {:error, [text | errors]}
  end

  defp valid_year_regex do
    ~r/\A\d{4}\Z/
  end
end
