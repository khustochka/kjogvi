defmodule KjogviWeb.ErrorHTML do
  @moduledoc """
  HTML error pages.

  `render/2` is invoked by the endpoint (see `:render_errors` in config) for any
  error status. The error may have happened before the session, scope or CSP nonce
  were set, or because the database is down, so that page is a self-contained
  document relying on none of them. On a standalone site it has that site's header
  and no mention of the communal one.
  """
  use KjogviWeb, :html

  @doc """
  The 404 page within the app layout, for plugs that respond after the scope is
  set.
  """
  def not_found(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.error_message status={404} title="Not Found" />
    </Layouts.app>
    """
  end

  def render(template, assigns) do
    {status, _format} = Integer.parse(template)

    assigns = %{
      status: status,
      title: Phoenix.Controller.status_message_from_template(template),
      standalone: standalone?(assigns)
    }

    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>{@title}{if !@standalone, do: " · Kjogvi"}</title>
        <link rel="icon" type="image/png" sizes="32x32" href="/favicon-32x32.png" />
        <link rel="icon" type="image/png" sizes="16x16" href="/favicon-16x16.png" />
        <link
          href="https://fonts.googleapis.com/css2?family=Rubik:ital,wght@0,300..900;1,300..900&display=swap"
          rel="stylesheet"
        />
        <link rel="stylesheet" href={~p"/assets/css/app.css"} />
      </head>
      <body class="bg-white">
        <div class="max-w-screen-2xl min-h-screen mx-auto shadow-2xl">
          <Layouts.standalone_header :if={@standalone} />
          <header
            :if={!@standalone}
            class="bg-bg-beige border-b border-menu-border px-4 sm:px-6 lg:px-8 py-5"
          >
            <nav aria-label="Main" class="mx-auto max-w-5xl">
              <ul class="flex flex-wrap items-center justify-center gap-x-8 gap-y-2">
                <li><.menu_link href={~p"/"}>Home</.menu_link></li>
                <li><.menu_link href={~p"/community/lifelist"}>Lifelist</.menu_link></li>
                <li><.menu_link href={~p"/community/photos"}>Photos</.menu_link></li>
              </ul>
            </nav>
          </header>
          <main class="mx-auto max-w-5xl px-4 sm:px-6 lg:px-8">
            <.error_message status={@status} title={@title} />
          </main>
        </div>
      </body>
    </html>
    """
  end

  defp standalone?(%{conn: conn}), do: KjogviWeb.SiteDispatcher.standalone?(conn)
  defp standalone?(_assigns), do: false

  attr :status, :integer, required: true
  attr :title, :string, required: true

  defp error_message(assigns) do
    ~H"""
    <div id="error-page" class="py-16 text-center">
      <p class="font-header text-6xl font-semibold text-stone-400">{@status}</p>
      <.h1 class="mt-4">{@title}</.h1>
      <p class="mt-4 text-stone-600">{explanation(@status)}</p>
    </div>
    """
  end

  attr :href, :string, required: true
  slot :inner_block, required: true

  defp menu_link(assigns) do
    ~H"""
    <.link
      href={@href}
      class="font-header text-xl font-medium text-blue-menu no-underline border-b-2 border-transparent pb-0.5 hover:border-blue-menu-border hover:text-blue-menu-hover"
      phx-no-format
    >{render_slot(@inner_block)}</.link>
    """
  end

  defp explanation(404), do: "There is no page at this address, or it is no longer available."
  defp explanation(status) when status >= 500, do: "Something went wrong. Please try again later."
  defp explanation(_status), do: "This request could not be processed."
end
