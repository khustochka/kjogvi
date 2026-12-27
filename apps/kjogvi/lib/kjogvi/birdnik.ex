defmodule Kjogvi.Birdnik do
  @moduledoc """
  Import of external checklists through Birdnik, an external checklists
  service.

  Every exchange is asynchronous: Kjógvi asks Birdnik (`Birdnik.Client`) to
  preload or fetch, Birdnik answers `202`, and later pushes the result to a
  callback URL that the web layer passes in and routes back here:

    * **Preload** (`request_preload/2` → `apply_preload/2` / `preload_failed/2`):
      Birdnik pushes the complete list of unsubmitted checklists,
      stored as `ExternalChecklist`s for review.
    * **Import** (`request_import/2` → `import_checklist/3`): the reviewed
      checklists that have a location picked are fetched, and Birdnik pushes
      each one, which becomes a `Kjogvi.Birding.Checklist` at that location.
      The picked location is remembered for the checklist's eBird location
      (`Kjogvi.Ebird.UserLocation`), unless that is mapped already.

  Requests carry the user's Birdnik account (`Kjogvi.ExternalAccounts`) as
  credentials; without one they fail before reaching Birdnik.

  Changes are broadcast on the user's topic (`subscribe/1`) as
  `{:birdnik, :preloaded, count}`, `{:birdnik, :preload_failed, message}` and
  `{:birdnik, :checklist_updated, external_checklist}`.
  """

  require Logger

  alias Kjogvi.Accounts
  alias Kjogvi.Birding
  alias Kjogvi.Birding.Checklist
  alias Kjogvi.Birdnik.ChecklistConverter
  alias Kjogvi.Birdnik.Client
  alias Kjogvi.Birdnik.ExternalChecklist
  alias Kjogvi.Birdnik.ExternalChecklist.Query
  alias Kjogvi.Birdnik.ExternalChecklistPreload
  alias Kjogvi.Ebird.UserLocation
  alias Kjogvi.ExternalAccounts
  alias Kjogvi.ExternalAccounts.ExternalAccount
  alias Kjogvi.Repo
  alias Kjogvi.Util.PubSubTopic

  @preload_error "Birdnik could not load checklists from eBird."
  @fetch_error "Birdnik could not fetch the checklist from eBird."
  @unreadable_error "Birdnik sent a checklist in an unexpected format."
  @unreadable_preload_error "Birdnik sent checklists in an unexpected format."
  @no_account_error "No Birdnik account linked. Add one in Settings, under Linked accounts."

  def configured?, do: present?(config(:url))

  @doc """
  Whether the user gets Birdnik: it is configured for the site and an
  administrator has turned it on for the user (`Kjogvi.Settings.User`).
  """
  def enabled?(user), do: configured?() and Kjogvi.Settings.User.birdnik_enabled?(user)

  @doc """
  Turns Birdnik on or off for the user.
  """
  def set_enabled(user, enabled) when is_boolean(enabled) do
    {:ok, _} = Kjogvi.Settings.User.put(user, :birdnik_enabled, enabled)
    :ok
  end

  @doc """
  The token Birdnik sends on callbacks; nil when unset.
  """
  def callback_token, do: blank_to_nil(config(:callback_token))

  @doc """
  The base URL Birdnik calls back on, overriding the endpoint URL; nil when unset.
  """
  def callback_base_url, do: blank_to_nil(config(:callback_url))

  def subscribe(user) do
    Phoenix.PubSub.subscribe(Kjogvi.PubSub, topic(user))
  end

  @doc """
  The checklists to review, each with the parent suggested for a new location:
  the common location of its eBird county, state/province or country.
  """
  def list_reviewable(user) do
    checklists =
      Query.base()
      |> Query.by_user(user)
      |> Query.reviewable()
      |> Query.newest_first()
      |> Kjogvi.Geo.Location.Query.preload_levels()
      |> Repo.all()

    regions = checklists |> Enum.map(&region_names/1) |> Kjogvi.Geo.Ebird.resolve_display_names()

    Enum.map(
      checklists,
      &%{&1 | suggested_parent_id: Map.fetch!(regions, region_names(&1)).location_id}
    )
  end

  defp region_names(external_checklist) do
    {external_checklist.county, external_checklist.state_prov, external_checklist.country}
  end

  def last_preload_at(user) do
    case Repo.get_by(ExternalChecklistPreload, user_id: user.id) do
      %ExternalChecklistPreload{preloaded_at: preloaded_at} -> preloaded_at
      nil -> nil
    end
  end

  def request_preload(user, callback_url) do
    with {:ok, credentials} <- credentials(user) do
      Client.request_preload(credentials, callback_url)
    end
  end

  defp credentials(user) do
    with %ExternalAccount{username: username} = account <-
           ExternalAccounts.get_external_account(user, :birdnik),
         password when is_binary(password) <- ExternalAccount.secret(account, :password) do
      {:ok, %{username: username, password: password}}
    else
      _ -> {:error, @no_account_error}
    end
  end

  @doc """
  Applies a preload: `rows` is the complete list of unsubmitted checklists, as
  pushed by Birdnik. Checklists already imported are skipped; the rest are
  upserted, keeping the review state (location, status) of existing ones.
  Pending and failed checklists missing from the list (e.g. submitted on eBird
  meanwhile) are removed. A checklist without a location gets the one its eBird
  location is mapped to by the eBird data import (`Kjogvi.Ebird.UserLocation`),
  when the name, county and state/province match exactly one; failing that, the
  one location visible to the user named the same.

  A list with any malformed row is rejected whole, as dropping the row would
  remove its pending checklist: the raw error is only logged, and both the
  result and the `:preload_failed` broadcast carry `@unreadable_preload_error`.
  """
  def apply_preload(user, rows) do
    case preload_rows(rows) do
      {:ok, rows} ->
        store_preload(user, Enum.uniq_by(rows, & &1.external_id))

      {:error, error} ->
        Logger.warning("Birdnik sent an unreadable preload for user #{user.id}: #{error}")
        broadcast(user, {:preload_failed, @unreadable_preload_error})
        {:error, @unreadable_preload_error}
    end
  end

  defp preload_rows(rows) do
    rows
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {row, index}, {:ok, acc} ->
      case ExternalChecklist.preload_attrs(row) do
        {:ok, attrs} -> {:cont, {:ok, [attrs | acc]}}
        {:error, error} -> {:halt, {:error, "row #{index}: #{preload_error(error)}"}}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp preload_error(%Ecto.Changeset{} = changeset), do: changeset_message(changeset)
  defp preload_error(message), do: message

  defp store_preload(user, rows) do
    pushed_ids = Enum.map(rows, & &1.external_id)
    imported_ids = imported_ebird_ids(user, pushed_ids)
    now = DateTime.utc_now()

    entries =
      for row <- rows, row.external_id not in imported_ids do
        Map.merge(row, %{user_id: user.id, inserted_at: now, updated_at: now})
      end

    {:ok, _} =
      Repo.transact(fn ->
        Query.base()
        |> Query.by_user(user)
        |> Query.with_status([:pending, :failed])
        |> Query.excluding_external_ids(pushed_ids)
        |> Repo.delete_all()

        Repo.insert!(%ExternalChecklistPreload{user_id: user.id, preloaded_at: now},
          on_conflict: [set: [preloaded_at: now]],
          conflict_target: :user_id
        )

        Repo.insert_all(ExternalChecklist, entries,
          on_conflict:
            {:replace, (ExternalChecklist.preload_fields() -- [:external_id]) ++ [:updated_at]},
          conflict_target: [:user_id, :external_id]
        )

        {:ok, automatch_locations(user)}
      end)

    broadcast(user, {:preloaded, length(entries)})
    {:ok, length(entries)}
  end

  defp automatch_locations(user) do
    unmatched =
      Query.base()
      |> Query.by_user(user)
      |> Query.reviewable()
      |> Query.without_location()
      |> Repo.all()

    names = unmatched |> Enum.map(& &1.location_name) |> Enum.reject(&is_nil/1) |> Enum.uniq()

    mapped =
      UserLocation.Query.by_user(user)
      |> UserLocation.Query.mapped_by_names(names)
      |> Repo.all()
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    regions = unmatched |> Enum.map(&region_names/1) |> Kjogvi.Geo.Ebird.resolve_display_names()
    by_name = Kjogvi.Geo.checklist_location_ids_by_names(user, names)

    for external_checklist <- unmatched,
        location_id = automatch(external_checklist, mapped, regions, by_name) do
      external_checklist
      |> ExternalChecklist.location_changeset(%{location_id: location_id})
      |> Repo.update!()
    end
  end

  defp automatch(
         %{location_name: name, county: county} = external_checklist,
         mapped,
         regions,
         by_name
       ) do
    %{state_code: state_code} = Map.fetch!(regions, region_names(external_checklist))
    only_one(mapped[{name, county, state_code}]) || only_one(by_name[name])
  end

  defp only_one(nil), do: nil

  defp only_one(location_ids) do
    case Enum.uniq(location_ids) do
      [location_id] -> location_id
      _ -> nil
    end
  end

  @doc """
  Handles a preload failure reported by Birdnik. Its message is a raw
  scraper error, so it is only logged; subscribers get `@preload_error`.
  """
  def preload_failed(user, message) do
    Logger.warning("Birdnik preload failed for user #{user.id}: #{message}")
    broadcast(user, {:preload_failed, @preload_error})
  end

  @doc """
  Saves the picked locations, `%{external_checklist_id => location_id}` with
  form-style string values (blank clears the location).
  """
  def set_locations(user, selections) do
    reviewable =
      Query.base()
      |> Query.by_user(user)
      |> Query.reviewable()
      |> Query.by_ids(Map.keys(selections))
      |> Repo.all()

    for external_checklist <- reviewable do
      location_id = Map.fetch!(selections, to_string(external_checklist.id))

      {:ok, _} =
        external_checklist
        |> ExternalChecklist.location_changeset(%{location_id: location_id})
        |> Repo.update()
    end

    :ok
  end

  @doc """
  Asks Birdnik to fetch the reviewable checklists that have a location picked.
  They are marked `requested` first, as Birdnik may push results before it
  responds; if the request fails they are marked `failed`. Without a linked
  Birdnik account they are left as they are.
  """
  def request_import(user, callback_url) do
    checklists =
      Query.base()
      |> Query.by_user(user)
      |> Query.reviewable()
      |> Query.with_location()
      |> Repo.all()

    with [_ | _] <- checklists,
         {:ok, credentials} <- credentials(user) do
      fetch(credentials, checklists, callback_url)
    else
      [] -> {:ok, []}
      error -> error
    end
  end

  defp fetch(credentials, checklists, callback_url) do
    ids = Enum.map(checklists, & &1.id)
    set_status(Query.by_ids(Query.base(), ids), :requested, nil)

    case Client.request_fetch(credentials, Enum.map(checklists, & &1.external_id), callback_url) do
      :ok ->
        {:ok, checklists}

      {:error, message} ->
        Query.base()
        |> Query.by_ids(ids)
        |> Query.with_status(:requested)
        |> set_status(:failed, message)

        {:error, message}
    end
  end

  @doc """
  Imports a checklist pushed by Birdnik: `result` is `{:ok, data}` with the
  fetched checklist, or `{:error, message}` when Birdnik could not fetch it.
  A failure marks the external checklist `failed` and returns
  `{:error, {:failed, message}}`. A checklist the user already has under the
  same eBird id (e.g. a concurrent delivery of the same checklist) is marked
  `imported` and reported as `{:error, :already_imported}`, as is a failure
  for a checklist imported meanwhile.
  """
  def import_checklist(user, external_id, result) do
    external_checklist =
      Query.base()
      |> Query.by_user(user)
      |> Query.by_external_id(external_id)
      |> Repo.one()

    case external_checklist do
      nil -> {:error, :not_found}
      %ExternalChecklist{status: :imported} -> {:error, :already_imported}
      external_checklist -> do_import(user, external_checklist, result)
    end
  end

  # Birdnik's message is a raw scraper error, so it is only logged.
  defp do_import(_user, external_checklist, {:error, message}) do
    Logger.warning("Birdnik could not fetch #{external_checklist.external_id}: #{message}")
    fail(external_checklist, @fetch_error)
  end

  defp do_import(_user, %ExternalChecklist{location_id: nil} = external_checklist, {:ok, _}) do
    fail(external_checklist, "No location selected.")
  end

  defp do_import(user, external_checklist, {:ok, data}) do
    opts =
      user
      |> Accounts.get_user_preferences()
      |> Map.take([:record_motorless, :record_heard_only])
      |> Keyword.new()

    with {:ok, attrs, user_location_attrs} <- convert(external_checklist, data, opts),
         {:ok, attrs} <- resolve_taxa(user, attrs),
         {:ok, {checklist, external_checklist}} <-
           insert_checklist(user, external_checklist, attrs, user_location_attrs) do
      broadcast(user, {:checklist_updated, external_checklist})
      {:ok, checklist}
    else
      {:error, :ebird_id_taken} -> mark_imported(user, external_checklist)
      {:error, message} -> fail(external_checklist, message)
    end
  end

  # The conversion is pure, so anything it raises means data of an unexpected
  # shape; the raw error is only logged.
  defp convert(external_checklist, data, opts) do
    attrs =
      external_checklist.external_id
      |> ChecklistConverter.checklist_attrs(data, opts)
      |> Map.put(:location_id, external_checklist.location_id)

    {:ok, attrs, ChecklistConverter.user_location_attrs(data)}
  rescue
    exception ->
      Logger.warning(
        "Birdnik sent an unreadable checklist #{external_checklist.external_id}: " <>
          Exception.message(exception)
      )

      {:error, @unreadable_error}
  end

  defp mark_imported(user, external_checklist) do
    checklist =
      Checklist
      |> Birding.Checklist.Query.as_checklist()
      |> Birding.Checklist.Query.by_user(user)
      |> Birding.Checklist.Query.with_ebird_ids([external_checklist.external_id])
      |> Repo.one!()

    {:ok, external_checklist} = imported(external_checklist, checklist)

    broadcast(user, {:checklist_updated, external_checklist})
    {:error, :already_imported}
  end

  # A concurrent insert of the same eBird id waits for the other transaction
  # and then violates the unique index, surfacing as `:ebird_id_taken`.
  defp insert_checklist(user, external_checklist, attrs, user_location_attrs) do
    Repo.transact(fn ->
      with {:ok, checklist} <- Birding.create_imported_checklist(user, attrs),
           {:ok, external_checklist} <- imported(external_checklist, checklist),
           {:ok, _} <- remember_user_location(user, external_checklist, user_location_attrs) do
        {:ok, {checklist, external_checklist}}
      end
    end)
    |> case do
      {:error, %Ecto.Changeset{} = changeset} ->
        if ebird_id_taken?(changeset),
          do: {:error, :ebird_id_taken},
          else: {:error, changeset_message(changeset)}

      other ->
        other
    end
  end

  defp remember_user_location(_user, _external_checklist, nil), do: {:ok, nil}
  defp remember_user_location(_user, %{location_name: nil}, _attrs), do: {:ok, nil}

  defp remember_user_location(user, external_checklist, %{ebird_loc_id: ebird_loc_id} = attrs) do
    UserLocation.Query.by_user(user)
    |> UserLocation.Query.by_ebird_loc_id([ebird_loc_id])
    |> Repo.one()
    |> case do
      %UserLocation{location_id: nil} = user_location ->
        user_location
        |> UserLocation.changeset(%{location_id: external_checklist.location_id})
        |> Repo.update()

      %UserLocation{} = user_location ->
        {:ok, user_location}

      nil ->
        names = region_names(external_checklist)
        %{^names => %{state_code: state}} = Kjogvi.Geo.Ebird.resolve_display_names([names])

        %UserLocation{}
        |> UserLocation.changeset(
          Map.merge(attrs, %{
            user_id: user.id,
            name: external_checklist.location_name,
            county: external_checklist.county,
            state: state,
            location_id: external_checklist.location_id
          })
        )
        |> Repo.insert()
    end
  end

  defp imported(external_checklist, checklist) do
    external_checklist
    |> Ecto.Changeset.change(status: :imported, error: nil, checklist_id: checklist.id)
    |> Repo.update()
  end

  defp ebird_id_taken?(changeset) do
    case changeset.errors[:ebird_id] do
      {_message, opts} -> opts[:constraint] == :unique
      nil -> false
    end
  end

  # eBird species codes are shared by a species and its subspecies, so the
  # common name is matched first.
  defp resolve_taxa(user, attrs) do
    case Kjogvi.Accounts.default_book(user) do
      nil ->
        {:error, "No default taxonomy book."}

      book ->
        taxa = Enum.map(attrs.observations, & &1.taxon)

        by_name =
          book
          |> Ornitho.Finder.Taxon.by_names_en(Enum.map(taxa, & &1.name))
          |> Map.new(&{&1.name_en, &1})

        by_code =
          book
          |> Ornitho.Finder.Taxon.by_codes(taxa |> Enum.map(& &1.code) |> Enum.reject(&is_nil/1))
          |> Map.new(&{&1.code, &1})

        {observations, unknown} =
          Enum.reduce(attrs.observations, {[], []}, fn obs, {resolved, unknown} ->
            case by_name[obs.taxon.name] || by_code[obs.taxon.code] do
              nil ->
                {resolved, ["#{obs.taxon.name} (#{obs.taxon.code})" | unknown]}

              taxon ->
                key = Ornitho.Schema.Taxon.key(%{taxon | book: book})
                {[obs |> Map.delete(:taxon) |> Map.put(:taxon_key, key) | resolved], unknown}
            end
          end)

        case unknown do
          [] -> {:ok, %{attrs | observations: Enum.reverse(observations)}}
          _ -> {:error, "Unknown taxa: #{unknown |> Enum.reverse() |> Enum.join(", ")}."}
        end
    end
  end

  # Conditional, so a late failure (e.g. Birdnik's error for a repeated
  # delivery) cannot override a concurrent import: once that commits, the
  # update matches nothing.
  defp fail(external_checklist, message) do
    Query.base()
    |> Query.by_ids([external_checklist.id])
    |> Query.reviewable()
    |> set_status(:failed, message)
    |> case do
      [_] -> {:error, {:failed, message}}
      [] -> {:error, :already_imported}
    end
  end

  defp set_status(query, status, error) do
    {_, updated} =
      query
      |> Query.select_all()
      |> Repo.update_all(set: [status: status, error: error, updated_at: DateTime.utc_now()])

    for external_checklist <- updated do
      broadcast_to_user_id(external_checklist.user_id, {:checklist_updated, external_checklist})
    end

    updated
  end

  defp imported_ebird_ids(_user, []), do: []

  defp imported_ebird_ids(user, ebird_ids) do
    Checklist
    |> Birding.Checklist.Query.as_checklist()
    |> Birding.Checklist.Query.by_user(user)
    |> Birding.Checklist.Query.with_ebird_ids(ebird_ids)
    |> Birding.Checklist.Query.select_ebird_ids()
    |> Repo.all()
  end

  defp changeset_message(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
    |> flatten_errors()
    |> Enum.join("; ")
  end

  defp flatten_errors(errors, prefix \\ nil) do
    Enum.flat_map(errors, fn
      {field, messages} when is_list(messages) ->
        Enum.flat_map(messages, fn
          message when is_binary(message) -> ["#{label(prefix, field)} #{message}"]
          nested when is_map(nested) -> flatten_errors(nested, label(prefix, field))
        end)

      {field, nested} when is_map(nested) ->
        flatten_errors(nested, label(prefix, field))
    end)
  end

  defp label(nil, field), do: to_string(field)
  defp label(prefix, field), do: "#{prefix}.#{field}"

  defp broadcast(user, event), do: broadcast_to_user_id(user.id, event)

  defp broadcast_to_user_id(user_id, event) do
    Phoenix.PubSub.broadcast(Kjogvi.PubSub, topic(user_id), Tuple.insert_at(event, 0, :birdnik))
  end

  defp topic(%{id: user_id}), do: topic(user_id)
  defp topic(user_id), do: PubSubTopic.for_key({:birdnik, user_id})

  defp config(key), do: Application.get_env(:kjogvi, Kjogvi.Birdnik, [])[key]

  defp present?(value), do: is_binary(value) and value != ""

  defp blank_to_nil(value), do: if(present?(value), do: value)
end
