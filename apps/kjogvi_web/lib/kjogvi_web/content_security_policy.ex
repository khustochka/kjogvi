defmodule KjogviWeb.ContentSecurityPolicy do
  @moduledoc """
  Sets the `content-security-policy` header and a per-request script nonce,
  assigned as `:csp_nonce` for inline `<script>` tags (and passed to the
  LiveDashboard, Oban Web and mailbox preview mounts via `csp_nonce_assign_key`).

  Beyond `'self'`, the policy allows Google Fonts, Google Maps, and images from
  any HTTPS origin (S3 image hosts, static maps, map tiles).
  `style-src` keeps `'unsafe-inline'`: LiveView, Google Maps and our templates
  set `style` attributes, which nonces can't cover.

  Extra sources per directive (e.g. LiveDebugger in dev) come from config:

      config :kjogvi_web, KjogviWeb.ContentSecurityPolicy,
        script_src: ["http://127.0.0.1:4007"]
  """

  @behaviour Plug

  @google_maps ~w(https://*.googleapis.com https://*.gstatic.com https://*.google.com)

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    nonce = 18 |> :crypto.strong_rand_bytes() |> Base.encode64()

    conn
    |> Plug.Conn.assign(:csp_nonce, nonce)
    |> Plug.Conn.put_resp_header("content-security-policy", policy(nonce))
  end

  @doc false
  def policy(nonce) do
    [
      default_src: ["'self'"],
      base_uri: ["'self'"],
      object_src: ["'none'"],
      frame_ancestors: ["'self'"],
      form_action: ["'self'"],
      script_src: ["'self'", "'nonce-#{nonce}'" | @google_maps],
      style_src: ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com"],
      font_src: ["'self'", "https://fonts.gstatic.com"],
      img_src: ["'self'", "data:", "blob:", "https:"],
      connect_src: ["'self'" | @google_maps],
      worker_src: ["'self'", "blob:"]
    ]
    |> Enum.map_join("; ", fn {directive, sources} ->
      name = directive |> Atom.to_string() |> String.replace("_", "-")
      Enum.join([name | sources ++ extra_sources(directive)], " ")
    end)
  end

  defp extra_sources(directive) do
    :kjogvi_web
    |> Application.get_env(__MODULE__, [])
    |> Keyword.get(directive, [])
  end
end
