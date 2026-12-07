import Config

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Don't latch `Accounts.admin_exists?/0` so each call hits the per-test
# sandboxed database, keeping concurrent tests isolated.
config :kjogvi, :latch_admin_exists, false

# Store uploaded images under a throwaway tmp dir in tests, so they never land
# in the dev static folder (priv/static/uploads) alongside real uploads.
config :waffle,
  storage: Waffle.Storage.Local,
  storage_dir_prefix: Path.join(System.tmp_dir!(), "kjogvi_test_uploads")

# Pin the default taxonomy to the offline demo book, so tests are independent of
# the real default in config.exs (which changes with each eBird release) and
# never download a source file.
config :kjogvi, Kjogvi.Settings, default_taxonomy_importer: Ornitho.Importer.Demo.V1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :kjogvi, Kjogvi.Repo,
  hostname: System.get_env("DATABASE_HOST", "localhost"),
  port: System.get_env("DATABASE_PORT", "5498"),
  username: System.get_env("DATABASE_USER", "kjogvi"),
  password: System.get_env("DATABASE_PASSWORD", "kjogvi"),
  database: System.get_env("DATABASE_NAME", "kjogvi_test#{System.get_env("MIX_TEST_PARTITION")}"),
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :kjogvi_web, KjogviWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base:
    System.get_env("SECRET_KEY_BASE") ||
      "jLXo2VmGjoSu38kAI1A5a2G3KlSBPPqphTpCju+fXZmRX7qzcOT+ilFHuab6rsOy",
  server: false

config :kjogvi, Kjogvi.Vault,
  ciphers: [
    default:
      {Cloak.Ciphers.AES.GCM,
       tag: "AES.GCM.V1",
       key: Base.decode64!("R8TZ7yMAXbLjQRiXsfOyv4yGYeyT0Ntd+5wCoxIiI9g="),
       iv_length: 12}
  ]

# Print only warnings and errors during test (set DEBUG env var to print debug messages)
config :logger, level: if(System.get_env("DEBUG"), do: :debug, else: :warning)

# Keep dataset snapshots out of the repo tree (the default path is
# priv/datasets, which holds the real curated sources); tests that exercise the
# storage loop override the path per-test anyway.
#
# `otp_app: nil` is load-bearing: config deep-merges keyword lists, so without
# it the base config's `otp_app: :kjogvi` survives and `LocalAdapter` re-roots
# `:path` under the app's priv dir via `Application.app_dir/2` — pointing the
# storage back at the very files this override exists to avoid.
config :kjogvi, Kjogvi.Datasets,
  otp_app: nil,
  path: Path.join(System.tmp_dir!(), "kjogvi_test_datasets")

config :kjogvi, Kjogvi.Imports.Upload, path: Path.join(System.tmp_dir!(), "kjogvi_test_imports")

# Don't run queues or plugins in tests; jobs are asserted with `Oban.Testing`
# and driven explicitly via `Oban.drain_queue/2`.
config :kjogvi, Oban, testing: :manual

config :kjogvi, Kjogvi.Birdnik,
  url: "http://birdnik.test",
  token: "birdnik-token",
  callback_token: "birdnik-callback-token",
  req_options: [plug: {Req.Test, Kjogvi.Birdnik.Client}]

# In test we don't send emails
config :kjogvi, Kjogvi.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true
