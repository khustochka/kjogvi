defmodule KjogviWeb.Live.Admin.Users.Settings do
  @moduledoc """
  Admin page for the per-user settings (`Kjogvi.Settings.User`) of a single
  user: the login kill switch, Birdnik access, the standalone site token, and
  the user's (read-only) default taxonomy.

  Like the site settings page, the login flag is stored negatively
  (`login_disabled`) but presented positively — the page states whether *login*
  is enabled and labels the button with the action the click performs. Toggling
  goes through `Accounts.disable_user_login/1` / `enable_user_login/1`, so
  disabling also ends the user's active sessions.

  Birdnik (`birdnik_enabled`) is off by default and shown as the user's own
  flag; the user gets it
  only if Birdnik is also configured for the site (`Kjogvi.Birdnik.enabled?/1`).

  The standalone site token (`Kjogvi.Accounts.StandaloneSite`) is shown in full,
  as it has to be copied into the reverse proxy's configuration.

  The default taxonomy (`user.default_book_signature`) is shown but not
  editable: it pins which taxonomy the user's observations are recorded
  against, so it can only change through an explicit taxonomy migration, never a
  settings form.
  """

  use KjogviWeb, :live_view

  require Kjogvi.Config

  alias Kjogvi.Accounts
  alias Kjogvi.Accounts.StandaloneSite
  alias Kjogvi.Accounts.User

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    user = Accounts.get_user!(id)

    {:ok,
     socket
     |> assign(:page_title, "#{User.display_name(user)} — Settings")
     |> assign(:user, user)
     |> assign(:default_book, Accounts.default_book(user))
     |> assign(:birdnik_configured, Kjogvi.Birdnik.configured?())
     |> assign_login_state()
     |> assign_birdnik_state()}
  end

  @impl true
  def handle_event("toggle_birdnik", _params, socket) do
    %{user: user, birdnik_enabled: enabled} = socket.assigns
    :ok = Kjogvi.Birdnik.set_enabled(user, not enabled)

    {:noreply,
     socket
     |> put_flash(
       :info,
       "Birdnik #{if enabled, do: "disabled", else: "enabled"} for #{User.display_name(user)}."
     )
     |> assign_birdnik_state()}
  end

  def handle_event("toggle_login", _params, socket) do
    user = socket.assigns.user

    {verb, _} =
      if socket.assigns.login_enabled do
        {"disabled", Accounts.disable_user_login(user)}
      else
        {"enabled", Accounts.enable_user_login(user)}
      end

    {:noreply,
     socket
     |> put_flash(:info, "Login #{verb} for #{User.display_name(user)}.")
     |> assign_login_state()}
  end

  def handle_event("generate_standalone_token", _params, socket) do
    {:ok, user} = StandaloneSite.generate_token(socket.assigns.user)

    {:noreply,
     socket
     |> put_flash(:info, "Standalone site token generated for #{User.display_name(user)}.")
     |> assign(:user, user)}
  end

  def handle_event("revoke_standalone_token", _params, socket) do
    {:ok, user} = StandaloneSite.revoke_token(socket.assigns.user)

    {:noreply,
     socket
     |> put_flash(:info, "Standalone site token revoked for #{User.display_name(user)}.")
     |> assign(:user, user)}
  end

  defp assign_login_state(socket) do
    assign(socket, :login_enabled, not Accounts.login_disabled?(socket.assigns.user))
  end

  defp assign_birdnik_state(socket) do
    assign(
      socket,
      :birdnik_enabled,
      Kjogvi.Settings.User.birdnik_enabled?(socket.assigns.user)
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <.link navigate={~p"/admin/users"} class="text-sm text-forest-600 hover:underline">
          ← Back to users
        </.link>

        <.header_with_subheader>
          User Settings
          <:subheader>{@user.nickname}</:subheader>
        </.header_with_subheader>

        <section id="default-taxonomy" class="border border-slate-300 rounded-lg p-6">
          <.h2 class="mb-4!">Default Taxonomy</.h2>

          <.default_taxonomy
            id="taxonomy-value"
            signature={@user.default_book_signature}
            book={@default_book}
            class="text-lg font-medium text-slate-900 mb-2"
          />
        </section>

        <section id="access-flags" class="border border-slate-300 rounded-lg p-6">
          <.h2 class="mb-4!">Access</.h2>

          <p class="text-sm text-slate-700 mb-4">
            Bar this user from signing in. Disabling ends their active sessions immediately.
          </p>

          <div class="flex items-center justify-between gap-4">
            <.h3
              id="login-state"
              class={[
                "mb-0!",
                if(@login_enabled, do: "text-emerald-700!", else: "text-rose-700!")
              ]}
            >
              Login {if @login_enabled, do: "enabled", else: "disabled"}
            </.h3>

            <.button
              id="toggle-login"
              phx-click="toggle_login"
              variant={if @login_enabled, do: "danger", else: "primary"}
              class="shrink-0"
            >
              {if @login_enabled, do: "Disable login", else: "Enable login"}
            </.button>
          </div>
        </section>

        <section id="birdnik" class="border border-slate-300 rounded-lg p-6">
          <.h2 class="mb-4!">Birdnik</.h2>

          <p class="text-sm text-slate-700 mb-4">
            Let this user link a Birdnik account and import external checklists through it.
          </p>
          <p
            :if={not @birdnik_configured}
            id="birdnik-not-configured"
            class="text-sm text-rose-700 mb-4"
          >
            Birdnik is not configured for this site, so no user gets it.
          </p>

          <div class="flex items-center justify-between gap-4">
            <.h3
              id="birdnik-state"
              class={[
                "mb-0!",
                if(@birdnik_enabled, do: "text-emerald-700!", else: "text-slate-600!")
              ]}
            >
              Birdnik {if @birdnik_enabled, do: "enabled", else: "disabled"}
            </.h3>

            <.button
              id="toggle-birdnik"
              phx-click="toggle_birdnik"
              variant={if @birdnik_enabled, do: "danger", else: "primary"}
              class="shrink-0"
            >
              {if @birdnik_enabled, do: "Disable Birdnik", else: "Enable Birdnik"}
            </.button>
          </div>
        </section>

        <section id="standalone-site" class="border border-slate-300 rounded-lg p-6">
          <.h2 class="mb-4!">Standalone site</.h2>

          <p class="text-sm text-slate-700 mb-4">
            Serve this user's public pages on a separate domain as their personal site.
            The token tells the app whose site a request is for.
          </p>

          <div class="flex flex-wrap items-center justify-between gap-4">
            <p :if={is_nil(@user.standalone_token)} id="standalone-token-none" class="text-slate-600">
              No token
            </p>
            <div
              :if={@user.standalone_token}
              class="flex items-center gap-2 rounded-lg border border-slate-300 bg-slate-50 py-1.5 pl-3 pr-1.5"
            >
              <code
                id="standalone-token"
                class="break-all text-slate-900"
                phx-no-format
              >{@user.standalone_token}</code>
              <.copy_button id="copy-standalone-token" target="standalone-token" label="Copy token" />
            </div>
            <%= Kjogvi.Config.with_dev_routes do %>
              <.link
                :if={@user.standalone_token}
                id="view-standalone-site"
                href={KjogviWeb.DevStandaloneProxy.url(@user, @socket.host_uri)}
                target="_blank"
                class="text-sm text-forest-600 hover:underline"
                phx-no-format
              >View standalone site</.link>
            <% end %>

            <div class="flex flex-wrap gap-2">
              <.button
                id="generate-standalone-token"
                phx-click="generate_standalone_token"
                data-confirm={
                  @user.standalone_token &&
                    "The current token will stop working, taking the site down until the new one is configured. Continue?"
                }
              >
                {if @user.standalone_token, do: "Regenerate token", else: "Generate token"}
              </.button>
              <.button
                :if={@user.standalone_token}
                id="revoke-standalone-token"
                phx-click="revoke_standalone_token"
                data-confirm="This will take the standalone site down. Continue?"
                variant="danger"
              >
                Revoke token
              </.button>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
