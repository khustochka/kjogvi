defmodule KjogviWeb.Live.My.Imports.Index do
  @moduledoc """
  The user's import tasks.
  """

  use KjogviWeb, :live_view

  alias KjogviWeb.Live.My.Imports

  on_mount {Imports.Legacy, :attach}
  on_mount {Imports.Birdnik, :attach}

  def mount(_params, _session, %{assigns: assigns} = socket) do
    {:ok,
     socket
     |> assign(:page_title, "Import Tasks")
     |> assign(
       :imports,
       Enum.filter(imports(), fn {_, _, _, condition_func} ->
         condition_func.(assigns.current_scope.current_user)
       end)
     )}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.h1>Import Tasks</.h1>

      <ul class="space-y-8">
        <li
          :for={{module, header, id, _} <- @imports}
          class="border border-slate-300 rounded-lg p-6"
        >
          <.h2 class="mb-4!">{header}</.h2>
          <.live_component
            module={module}
            user={@current_scope.current_user}
            scope={@current_scope}
            id={id}
          />
        </li>
      </ul>
    </Layouts.app>
    """
  end

  defp imports do
    [
      {Imports.Legacy, "Legacy Import", "legacy-import", &Imports.Legacy.available?/1},
      {Imports.Birdnik, "External Checklists", "birdnik-import", &Imports.Birdnik.available?/1}
    ]
  end
end
