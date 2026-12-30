defmodule KjogviWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.

  See config/config.exs.
  """
  use KjogviWeb, :html

  # If you want to customize your error pages,
  # uncomment the embed_templates/1 call below
  # and add pages to the error directory:
  #
  #   * lib/kjogvi_web/controllers/error_html/404.html.heex
  #   * lib/kjogvi_web/controllers/error_html/500.html.heex
  #
  embed_templates "error_html/*"

  @doc """
  The 404 page within the app layout, for plugs that respond after the scope is
  set. Endpoint errors have no scope to rely on and use the bare templates.
  """
  def not_found(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.h1>Not Found</.h1>
    </Layouts.app>
    """
  end

  # The default is to render a plain text page based on
  # the template name. For example, "404.html" becomes
  # "Not Found".
  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
