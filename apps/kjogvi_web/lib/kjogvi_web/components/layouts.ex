defmodule KjogviWeb.Layouts do
  @moduledoc """
  Layouts of the application.

  `root` is the HTML skeleton set in the router. Pages wrap their content in
  `app/1`, which renders the menus, flash messages and page container; the setup
  pages are bare.
  """

  use KjogviWeb, :html

  import KjogviWeb.Partials

  alias KjogviWeb.Paths.StandalonePath

  embed_templates "layouts/*"

  @doc """
  The app layout.

  The scope's area decides the chrome: public for `:community` and `:user`,
  private for `:private` and `:admin`. A standalone site has its own, with nothing
  of the communal site in it.

  ## Examples

      <Layouts.app flash={@flash} current_scope={@current_scope}>
        <.h1>Lifelist</.h1>
      </Layouts.app>
  """
  attr :flash, :map, required: true
  attr :current_scope, Kjogvi.Scope, required: true

  attr :container_class, :string, default: "max-w-5xl", doc: "width of the page container"

  slot :inner_block, required: true

  def app(assigns) do
    case chrome(assigns.current_scope) do
      :public -> public_chrome(assigns)
      :private -> private_chrome(assigns)
      :standalone -> standalone_chrome(assigns)
    end
  end

  @doc """
  Adapts `app/1` to the `{module, template}` layout that `ornitho_web` expects.
  """
  def taxonomy(assigns) do
    ~H"""
    <.app flash={@flash} current_scope={@current_scope}>
      {@inner_content}
    </.app>
    """
  end

  @doc """
  Header of a standalone site. Needs no assigns, so that the error page, which
  may be rendered before the scope is set, can use it too.
  """
  def standalone_header(assigns) do
    ~H"""
    <header
      id="standalone-header"
      class="bg-bg-beige border-b border-menu-border px-4 sm:px-6 lg:px-8 py-5"
    >
      <nav aria-label="Main" class="mx-auto max-w-5xl">
        <ul class="flex flex-wrap items-center justify-center gap-x-8 gap-y-2">
          <li :for={{label, path} <- standalone_menu()}>
            <.link
              href={path}
              class="font-header text-xl font-medium text-blue-menu no-underline border-b-2 border-transparent pb-0.5 hover:border-blue-menu-border hover:text-blue-menu-hover"
              phx-no-format
            >{label}</.link>
          </li>
        </ul>
      </nav>
    </header>
    """
  end

  defp standalone_menu do
    [
      {"Home", StandalonePath.home()},
      {"Lifelist", StandalonePath.lifelist(nil, nil, [])},
      {"Photos", StandalonePath.photos(1)}
    ]
  end

  # The scope is absent when a page is rendered outside the browser pipeline.
  defp title_suffix(%{standalone: true}), do: nil
  defp title_suffix(_scope), do: " · Kjogvi"

  defp chrome(%{standalone: true}), do: :standalone
  defp chrome(%{area: area}) when area in [:private, :admin], do: :private
  defp chrome(%{area: area}) when area in [:community, :user], do: :public
end
