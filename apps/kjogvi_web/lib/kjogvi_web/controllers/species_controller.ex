defmodule KjogviWeb.SpeciesController do
  use KjogviWeb, :controller

  alias Kjogvi.Pages.Species

  @spec show(Plug.Conn.t(), any()) :: Plug.Conn.t()
  def show(conn, %{"slug" => slug} = _params) do
    species = Species.from_slug!(slug)

    conn
    |> assign(:page_title, species.name_sci)
    |> assign(:species, species)
    |> render(:show)
  end
end
