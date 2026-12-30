defmodule KjogviWeb.Layouts do
  @moduledoc """
  Layouts of the application.

  `root` is the HTML skeleton set in the router. Pages wrap their content in
  `app/1`, which renders the menus, flash messages and page container; the setup
  pages are bare.
  """

  use KjogviWeb, :html

  import KjogviWeb.Partials

  embed_templates "layouts/*"

  @doc """
  The app layout.

  The scope's area decides the chrome: public for `:community` and `:user`,
  private for `:private` and `:admin`.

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

  defp chrome(%{area: area}) when area in [:private, :admin], do: :private
  defp chrome(%{area: area}) when area in [:community, :user], do: :public
end
