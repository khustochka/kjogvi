defmodule KjogviWeb.Live.My.Settings.LinkedAccounts do
  @moduledoc """
  The user's accounts on third-party services (`Kjogvi.ExternalAccounts`).
  Stored secrets are never sent back to the browser; a blank secret field keeps
  the saved one. The fields hold another service's credentials, not Kjógvi's,
  so browser autofill and 1Password are kept off them.

  The Birdnik account is offered only to users who get Birdnik
  (`Kjogvi.Birdnik.enabled?/1`).
  """

  use KjogviWeb, :live_view

  alias Kjogvi.ExternalAccounts
  alias Kjogvi.ExternalAccounts.ExternalAccount

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.h1>Account Settings</.h1>

      <.account_settings active={:linked_accounts}>
        <.h2>Linked accounts</.h2>

        <p :if={not @birdnik_enabled} id="no-linked-accounts" class="mt-8 text-zinc-600">
          No linked accounts are available.
        </p>

        <section :if={@birdnik_enabled} id="birdnik-account" class="mt-8">
          <h3 class="text-xl font-header font-semibold leading-none text-zinc-500">
            Birdnik
          </h3>
          <p class="mt-2 text-sm text-zinc-500">
            Used to import external checklists through Birdnik.
          </p>

          <.form
            for={@birdnik_form}
            id="birdnik_form"
            phx-change="validate_birdnik"
            phx-submit="save_birdnik"
            class="mt-6 space-y-6"
          >
            <CoreComponents.input
              field={@birdnik_form[:username]}
              type="text"
              label="Username"
              autocomplete="off"
              data-1p-ignore
              required
            />
            <.input
              name="birdnik[credentials][password]"
              id="birdnik_password"
              type="password"
              label="Password"
              value=""
              autocomplete="off"
              data-1p-ignore
              placeholder={@birdnik_password_saved? && "Encrypted"}
              class="placeholder:italic placeholder:text-zinc-400"
              aria-describedby={@birdnik_password_saved? && "birdnik-password-saved"}
            />
            <p
              :if={@birdnik_password_saved?}
              id="birdnik-password-saved"
              class="text-sm text-zinc-500"
            >
              A password is saved. Leave blank to keep it.
            </p>

            <div class="flex flex-wrap items-center gap-4">
              <.button phx-disable-with="Saving...">Save</.button>
              <.button
                :if={@birdnik_account.id}
                id="remove-birdnik"
                type="button"
                variant="danger"
                phx-click="remove_birdnik"
                data-confirm="Remove your Birdnik account?"
              >
                Remove
              </.button>
            </div>
          </.form>
        </section>
      </.account_settings>
    </Layouts.app>
    """
  end

  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.current_user

    socket =
      socket
      |> assign(:page_title, "Linked accounts")
      |> assign(:birdnik_enabled, Kjogvi.Birdnik.enabled?(user))
      |> assign_birdnik(ExternalAccounts.get_or_build_external_account(user, :birdnik))

    {:ok, socket}
  end

  def handle_event(
        "validate_birdnik",
        %{"birdnik" => params},
        %{assigns: %{birdnik_enabled: true}} = socket
      ) do
    form =
      socket.assigns.birdnik_account
      |> ExternalAccounts.change_external_account(params)
      |> Map.put(:action, :validate)
      |> to_form(as: :birdnik)

    {:noreply, assign(socket, :birdnik_form, form)}
  end

  def handle_event(
        "save_birdnik",
        %{"birdnik" => params},
        %{assigns: %{birdnik_enabled: true}} = socket
      ) do
    user = socket.assigns.current_scope.current_user

    case ExternalAccounts.save_external_account(user, :birdnik, params) do
      {:ok, account} ->
        {:noreply,
         socket
         |> assign_birdnik(account)
         |> put_flash(:info, "Birdnik account saved.")}

      {:error, changeset} ->
        {:noreply,
         assign(
           socket,
           :birdnik_form,
           to_form(Map.put(changeset, :action, :insert), as: :birdnik)
         )}
    end
  end

  def handle_event("remove_birdnik", _params, %{assigns: %{birdnik_enabled: true}} = socket) do
    user = socket.assigns.current_scope.current_user
    {:ok, _} = ExternalAccounts.delete_external_account(socket.assigns.birdnik_account)

    {:noreply,
     socket
     |> assign_birdnik(ExternalAccounts.get_or_build_external_account(user, :birdnik))
     |> put_flash(:info, "Birdnik account removed.")}
  end

  defp assign_birdnik(socket, account) do
    socket
    |> assign(:birdnik_account, account)
    |> assign(:birdnik_password_saved?, ExternalAccount.secret(account, :password) != nil)
    |> assign(
      :birdnik_form,
      account |> ExternalAccounts.change_external_account() |> to_form(as: :birdnik)
    )
  end
end
