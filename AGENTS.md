# Kjógvi Codebase Instructions for AI Agents

This file is the source of truth. [`PHOENIX.md`](./PHOENIX.md) holds the stock, auto-generated Phoenix/Elixir usage rules; where they conflict, this file wins.

## Project Overview

**Kjógvi** is a Phoenix v1.8 umbrella project for bird observation tracking with ornithological taxonomy management. It combines birding/observation records with a comprehensive taxonomy system via the [Ornithologue](./apps/ornithologue/) library.

It is a **multi-user app**: any number of users register, keep their own birding records, and upload images. Registration can be closed via settings (see `Kjogvi.Settings`).

### Areas (scope)

Every request runs in an **area**, carried by `Kjogvi.Scope` (`apps/kjogvi/lib/kjogvi/scope.ex`). The area decides whose data is visible and whether private data is included:

- `:community` — aggregate public data across all users (the default). Routes under `/community`.
- `:user` — public data of a specific `subject_user`. Routes under `/users/:username`.
- `:private` — all data (incl. private) of the logged-in `current_user`. Routes under `/my`.
- `:admin` — administrative area. Routes under `/admin` (taxonomy, dashboard, Oban).

The browser pipeline calls `fetch_current_scope`; each scoped route group sets its area via `put_area_*` plugs and `mount_area_*` on_mounts (`KjogviWeb.UserAuth`). The scope struct holds `current_user`, `subject_user`, and `area`.

**Standalone sites.** A user's public pages can also be served on a separate domain as their personal site. The reverse proxy marks such requests with the user's token (`Kjogvi.Accounts.StandaloneSite`) in the `x-standalone-token` header, and `KjogviWeb.SiteDispatcher` sends them to `KjogviWeb.StandaloneRouter` instead of the main router. The scope is the `:user` area with `standalone: true` and no `current_user`; pages live at top-level URLs (`/`, `/lifelist`), and routes not listed in that router don't exist there. Link to pages that exist on both through the scope-aware helpers in `KjogviWeb.Paths`, not a literal `~p"/users/..."`. In dev, `http://<nickname>.localhost:4000` serves the site of a user who has a token (`KjogviWeb.DevStandaloneProxy`). In prod, each domain must be listed in `STANDALONE_DOMAINS`, or its LiveView sockets are refused.

**One LiveView often serves several areas** with different input data — e.g. `Live.Lifelist.Index` renders the community lifelist (`/community/lifelist`), a public user lifelist (`/users/:username/lifelist`), and the private lifelist (`/my/lifelist`); likewise `Live.Photos.Index`. Such LVs branch on `scope.area` rather than being duplicated.

### Architecture
- **Umbrella structure** with 4 apps in `/apps`:
  - `kjogvi`: Core business logic, data models, and contexts
  - `kjogvi_web`: Phoenix 1.8 LiveView web interface (main app)
  - `ornithologue`: Ornithological taxonomy library (reusable package)
  - `ornitho_web`: Taxonomy dashboard UI (composable into `kjogvi_web`)
- One Ecto repo (`Kjogvi.Repo`); taxonomy tables live in the `ornithologue` Postgres schema — see [Database / Ecto](#database--ecto).

## Critical Development Workflows

```bash
# Setup
mix setup                           # Install deps in all apps
docker compose up -d                # Start PostgreSQL (port 5498)

# Development
iex -S mix phx.server              # Start with IEx shell

# Testing & Quality
mix lint.fix                       # Auto-fix formatting + run lint (run before committing)
mix lint                           # Full linting: credo, dialyzer, xref cycles
MIX_ENV=test mix ecto.setup        # Create test database
mix test                           # Run tests with coverage

# Database
mix ecto.create                    # Create database
mix ecto.migrate                   # Run migrations
```

## Project-Specific Patterns

### Router
Routes are grouped by area (`/community`, `/users/:username`, `/my`, `/admin`), each with its own `pipe_through`, `put_area_*` plug, `live_session`, and `mount_area_*` on_mount. `/my` requires `:require_authenticated_user`; `/admin` requires `:require_admin`. The whole site is gated by `:require_setup`, which redirects to `/setup` until an admin user exists.

### Settings
[`Kjogvi.Settings`](./apps/kjogvi/lib/kjogvi/settings.ex) exposes site-wide feature flags / kill switches as intention-revealing functions (`registration_disabled?/0`, `forgot_reset_password_disabled?/0`, `confirmation_disabled?/0`). Values come from app config today; the private `get/2` is the single seam to swap for a DB lookup later.

### Auth LiveViews
Account/auth LiveViews live under `Live.Accounts.*` and are mounted at `/account` (login, register, reset-password, confirm). Registration also has a no-JS POST path (`/account/register`).

### Forms
Use `to_form(changeset)` in LiveView, access via `@form[:field]` in templates. Never pass `@changeset` to templates.

### Layouts
Every page (LiveView `render/1` and controller template) wraps its content in `<Layouts.app flash={@flash} current_scope={@current_scope}>`; nothing sets it for you, and a page without it has no menus or flash. The public or private chrome follows from the scope's area, so pages don't choose it. Pass `container_class` for a non-default page width. The exception is the taxonomy dashboard: `ornitho_web` takes a layout tuple, `{KjogviWeb.Layouts, :taxonomy}`.

### LiveView data
Default to plain assigns and lists. Don't reach for streams reflexively — use a stream only where it's genuinely warranted (large or append-heavy collections), not as the go-to.

### Links
**1. Pick the attribute by where the link goes.** `patch` for the same LiveView, `href` for everything else.

- `patch` — stays in the current LiveView process: only `handle_params/3` runs and only the diff is sent. For filters, sorting, pagination, tabs. Never for a controller route or another LiveView.
- `href` — a regular full page load. For any other page, LiveView or controller.
- `navigate` — starts another LiveView over the open socket, without a page reload, but only within the same `live_session`. Not needed for new links; existing ones are fine.

A `patch` link clicked before the LiveView has joined reloads the *current* page, losing the click. The slower the `mount`/`handle_params`, the longer that window, so keep them fast.

**2. For `href` only, pick the tag.** `<.link href={...}>` and `<a href={...}>` produce the same link; `patch`, `navigate` and `method` (e.g. `method="delete"`) work only with `<.link>`.

- In long lists use `<a>`. Its fixed parts, such as `class`, are sent once for all rows, while anything passed to `<.link>` (or any other component) is resent for every row.
- Elsewhere either is fine.

### Components
[`CoreComponents`](./apps/kjogvi_web/lib/kjogvi_web/components/core_components.ex) (`<.icon>`, `<.input>`, `<.button>`, `<.flash>`, etc.) is the stock module Phoenix generates. It's kept largely as-is for reference and should be replaced over time by more specific, purpose-built components for this app — prefer (or add) a dedicated component over reaching for a generic CoreComponent.

### Icons
Heroicons via the `<.icon>` component (e.g. `name="hero-star-solid"`); a few bespoke icons are bundled inline SVGs referenced by bare name, e.g. `<.icon name="car-slash" />` (motorless).

### Database / Ecto
One repo, `Kjogvi.Repo`. Taxonomy tables live in the same database under the `ornithologue` Postgres schema: `config :ornithologue, repo: Kjogvi.Repo, prefix: "ornithologue"` — the [Ornithologue](./apps/ornithologue/) library applies the prefix to all its operations via its `Ornitho.Repo` facade. Never query the taxonomy tables through `Kjogvi.Repo` directly; go through the Ornitho API (`Ornitho.Finder.*`, `Ornitho.Ops.*`), which handles the prefix. The `ornithologue` schema is installed by a regular main-repo migration calling `Ornitho.Migrations.up/1`.

**Migrations**: never hand-write a migration filename with a made-up timestamp (e.g. a round `...120000`). Generate it with `mix ecto.gen.migration <name>` (run inside `apps/kjogvi`), or if creating the file manually, take the version from the real current UTC time: `date -u +%Y%m%d%H%M%S`.

### Queries vs. context logic
Keep query-building out of context modules. Each schema has a dedicated `<Schema>.Query` submodule (e.g. [`Kjogvi.Geo.Location.Query`](./apps/kjogvi/lib/kjogvi/geo/location/query.ex), `Birding.Checklist.Query`, `Birding.Lifelist.Query`) that owns `import Ecto.Query` and exposes composable functions returning queries. Contexts call those functions and run the result; prefer **not** to `import Ecto.Query` in a context. Some older contexts still import it directly — that's the pattern being migrated away from, so new/changed code should add or extend a `Query` module instead.

### Telemetry
Prefer `:telemetry` for cross-cutting concerns: emit `:telemetry` events for logging and for lifecycle / domain events, and attach handlers (or PubSub broadcasts) to react to them — rather than threading logging and side-effects directly through business logic. This keeps contexts focused on their core work and observable from the outside.

### Birding Data
[`Kjogvi.Birding`](./apps/kjogvi/lib/kjogvi/birding.ex) is the checklists-and-observations context. A `Checklist` is a checklist — one dated visit at a `Location` (effort, weather, observers, …) — that `has_many` `Observation`s, each recording a taxon seen. Checklists are user-owned.

### Locations
Locations live in [`Kjogvi.Geo`](./apps/kjogvi/lib/kjogvi/geo.ex), with the [`Location`](./apps/kjogvi/lib/kjogvi/geo/location.ex) schema and its [`Location.Query`](./apps/kjogvi/lib/kjogvi/geo/location/query.ex) module. Every location has a required `location_type` and is either **user-belonging** (a `user_id` owner, managed by and private to that user) or **common** (a `nil` owner, shared across all users — see `Query.for_user/2`). The intended split: `country` and `subdivision1` are common, everything below is user-belonging; lower-level common locations (counties, cities, hotspots) may be added over time.

**Hierarchy via denormalized level FKs.** The ordered levels, top to bottom, are `country → subdivision1 → subdivision2 → city → site → section`. A location's place in the tree is stored not as a single `parent_id` but as one FK per level *above* `section`: `country_id, subdivision1_id, subdivision2_id, city_id, site_id`. Each names the ancestor at that level directly, so "everything under a country", a location's ancestor chain, and its full display name are plain FK reads — no recursion. `section` is the lowest level and is never an ancestor, so it has no FK column. Levels are skippable (a city may hang directly off a country).

- **Editing** sets a virtual `parent_id`; `Location.changeset/2` derives the five level FKs from the chosen parent (`level_fks_from_parent/1`). `parent_id_from_levels/1` / `ancestor_ids/1` read them back.
- **Invariants** are enforced in the changeset (`validate_slot_occupancy/2`): no FK at the location's own level or below, every non-country belongs to a country, and each ancestor's higher FKs stay prefix-consistent. Changing a `location_type` is band-checked (`validate_location_type_change/1`) and cascades descendants' FKs onto the new level column (`Geo.update_location/3` → `Query.move_descendants/3`).
- **Descendant queries** read the level FKs in reverse: `Query.child_locations/1` (self + all descendants), `Query.direct_children/1` (immediate children only).

**`special` type.** A `special` sits *outside* the ordered levels — it has no level of its own, so slot-occupancy is not enforced on it and it cannot be a hierarchy parent — and is an amalgamation of member locations joined via the `special_locations` table (`special_child_locations` / `special_parent_locations`). It *does* still carry level FKs: like any location it is placed under a parent, and the user is responsible for picking one that is the common denominator of its members (e.g. Lower 48 goes under United States). A multi-country special is simply left without a parent. A checklist counts toward a special when its location is a member or a descendant of one (`Query.special_descendant_ids/1`). Most list queries exclude specials explicitly; `Geo.get_specials/1` and `special_member_locations/1` handle them.

**Display names & privacy.** `Location.long_name/2` builds the comma-joined "own name, …, country" string from the preloaded level associations (`Query.preload_levels/1` / `level_assocs/0`). Pass `:private` to include every segment or `:public` to drop any `is_private` segment — privacy is *not* downward-closed, so a public location can still carry a private ancestor and must be filtered. `public_index` (distinct from `is_private`) marks the subset of locations offered as lifelist filters (`show_on_lifelist?/1`).

### Taxonomy
Managed by [ornithologue](./apps/ornithologue/) in the `ornithologue` DB schema; always access it through the Ornitho API. Mounted at `/taxonomy` with the `ornitho_web` macro.

### Images
[`Kjogvi.Images`](./apps/kjogvi/lib/kjogvi/images.ex) context; Waffle uploader (`Images.Uploader`) + libvips/Vix resizing (`Images.VixProcessor`). Variant filenames are computed at serve time, not stored — only the original `file` is persisted. URLs resolve against each image's own recorded `storage_backend` (not the env's current one), so images stay viewable across environments sharing a DB (prod-S3 image renders on local dev and vice versa).

### Background jobs
[`Kjogvi.Jobs`](./apps/kjogvi/lib/kjogvi/jobs.ex) wraps Oban with *observable exclusive* jobs. A worker built on `Jobs.Runtime.ExclusiveWorker` runs at most one job per **slot** (worker + identifying args); `Jobs.Runtime.Bridge` rebroadcasts Oban telemetry as PubSub lifecycle events. `Jobs.status/2` reads the slot's current state from `oban_jobs` as a `Util.AsyncResult`, so a freshly mounted LiveView can seed itself before following live broadcasts; `Jobs.progress/2` reports mid-run progress (durable on the job's `meta`, plus a PubSub broadcast). Jobs live under `Kjogvi.Jobs.*` (e.g. `LegacyImport`).

### Caching
[`Kjogvi.Cache`](./apps/kjogvi/lib/kjogvi/cache.ex) is an adapter front end — `Cache.Cachex` in normal operation, `Cache.None` (a no-op) where caching should be off, e.g. tests. Call `Kjogvi.Cache` rather than Cachex directly so the adapter stays swappable.

### Search
`Kjogvi.Search.Location` and `Kjogvi.Search.Taxon` back the autocomplete pickers, sharing `Search.WordMatch` for term matching. `KjogviWeb`'s autocomplete component highlights matches by wrapping the matched term in `<strong>` — relevant when asserting on suggestion text in tests.

### CSS
Tailwind v4 with new import syntax (no config). Never use `@apply`. Import JS into `app.js`, not inline `<script>` tags.

### Testing
`Phoenix.LiveViewTest` + `LazyHTML`. Assert elements by ID, not HTML. Test outcomes, not implementation.

Build test records with `Kjogvi.Factory` / `Ornitho.Factory` (ExMachina `insert/2`, `build/2`) rather than hand-rolled `Repo.insert!` helpers. If a test needs records of a schema that has no factory yet, add one.

Add and update tests for all new and changed code before committing, but be wary of creating tests covering already covered functionality.

## Key File References

| File | Purpose |
|------|---------|
| [mix.exs](./mix.exs) | Umbrella config, development aliases |
| [config/config.exs](./config/config.exs) | Ornithologue & Tailwind setup |
| [apps/kjogvi_web/lib/kjogvi_web/router.ex](./apps/kjogvi_web/lib/kjogvi_web/router.ex) | Main router, area route groups, auth pipelines |
| [apps/kjogvi_web/lib/kjogvi_web/standalone_router.ex](./apps/kjogvi_web/lib/kjogvi_web/standalone_router.ex) | Router of users' standalone sites |
| [apps/kjogvi/lib/kjogvi/scope.ex](./apps/kjogvi/lib/kjogvi/scope.ex) | `Kjogvi.Scope`: current/subject user + area |
| [apps/kjogvi/lib/kjogvi/settings.ex](./apps/kjogvi/lib/kjogvi/settings.ex) | Site-wide settings & feature flags |
| [apps/kjogvi_web/lib/kjogvi_web/user_auth.ex](./apps/kjogvi_web/lib/kjogvi_web/user_auth.ex) | Auth + `put_area_*` / `mount_area_*` on_mounts |
| [apps/kjogvi/lib/kjogvi/jobs.ex](./apps/kjogvi/lib/kjogvi/jobs.ex) | Exclusive background jobs on Oban: status, progress |
| [apps/kjogvi/lib/kjogvi/birding.ex](./apps/kjogvi/lib/kjogvi/birding.ex) | Birding context & checklist logic |
| [apps/kjogvi/lib/kjogvi/geo.ex](./apps/kjogvi/lib/kjogvi/geo.ex) | Geo context: location CRUD, hierarchy & lifelist queries |
| [apps/kjogvi/lib/kjogvi/geo/location.ex](./apps/kjogvi/lib/kjogvi/geo/location.ex) | Location schema: level-FK hierarchy, types, privacy |
| [apps/kjogvi/lib/kjogvi/geo/location/query.ex](./apps/kjogvi/lib/kjogvi/geo/location/query.ex) | Location queries: descendants, specials, name preloads |

## Essential Libraries

- **Req**: HTTP client (preferred over httpoison, tesla)
- **Phoenix LiveView**
- **Ecto**
- **Flop** — pagination in every app; paginate with it rather than rolling your own. Page-based (not cursor), backing the `/page/:page` routes. Both entry points return `{entries, %Flop.Meta{}}`; ordering comes from the query, so callers pass only `%{page:, page_size:}`.
  - `Kjogvi.Repo.paginate/2` in `kjogvi` / `kjogvi_web`. Page links are rendered by `KjogviWeb.PaginationComponents.pagination/1`, which takes the meta plus a `page -> path` function so each index keeps its own base path and filter/search params.
  - `Ornitho.Repo.flop/3` in `ornithologue` / `ornitho_web`, which additionally applies the `ornithologue` prefix via Flop's `query_opts`.
- **ExAws / ExAws.S3**: S3 storage backend for images (see the `storage_backend` note under Images)
- **Waffle** (`waffle` + `waffle_ecto`): file/image uploads (see Images)
- **Cachex**: caching
- **Tailwind v4**: No config, new import syntax
- **LazyHTML**: Testing assertions

## Common Pitfalls

1. Wrong area / missing scope — put routes under the right area group so the `put_area_*` plug and `mount_area_*` on_mount set `Kjogvi.Scope`; `/my` needs `:require_authenticated_user`, `/admin` needs `:require_admin`
2. Passing `@changeset` to templates — use `@form` from `to_form/2`
3. `import Ecto.Query` in a context — build queries in the schema's `<Schema>.Query` module instead
4. Raw Heroicons instead of `<.icon>` component
5. Accessing taxonomy tables through `Kjogvi.Repo` directly — they live in the `ornithologue` schema and must be reached through the Ornitho API (`Ornitho.Finder.*` / `Ornitho.Ops.*`), which applies the configured prefix

## Notes for AI Agents

### Elixir style

- Code assertively, not defensively. Elixir isn't strictly typed, but pattern matching makes it soft-typed — let a function's clauses/patterns state the shapes it accepts and let it crash (`FunctionClauseError`, `MatchError`) on anything else, rather than adding `if is_nil(x)`/`case`/guard fallbacks to tolerate shapes that shouldn't reach it.
- Before guarding against `nil` (or another unexpected shape) at the point you noticed it, check whether it can be eliminated upstream instead — e.g. a changeset/schema default, a query that shouldn't return it, a caller that should have already branched. Prefer fixing the source over adding a defensive check downstream.
- Reserve nil/shape guards for genuine boundaries: user input, external API responses, and other data Elixir's pattern matching can't have already constrained.

### Code organization

- Avoid partial imports (`import ..., only: ...`) unless necessary. In general, only use `import` where Phoenix/LiveView prescribes it — e.g. importing function components. Otherwise prefer calling the function with its module name, plus an `alias` if it helps.
- Follow the LiveView naming pattern: `KjogviWeb.Live.Something` lives in `apps/kjogvi_web/lib/kjogvi_web/live/something.ex` (this contradicts the Phoenix recommended pattern of `KjogviWeb.SmthLive`, but is my preference).
- Avoid adding utility functions unrelated to a module's topic (whether in a LiveView or elsewhere), especially trivial ones like converting `nil` to an empty string. Put them under `Kjogvi.Util`, or avoid them altogether.
- For multi-step database writes, use `Repo.transact/1` rather than `Ecto.Multi`. `Kjogvi.Accounts` still uses `Ecto.Multi` in places — that's the pattern being migrated away from, not an example to follow.

### Scope

- Notes above about patterns "being migrated away from" describe direction, not a standing invitation to refactor. Fix the pattern in code you're already changing; don't widen a task to fix it elsewhere.
- Same for adjacent cleanups you notice in passing: mention them, or log them to `PAPERCUTS.md` as a prospective change, rather than folding them into the current change.

### Documentation

- Update module and function documentation when making changes.
- Keep documentation concise. Don't explain what's obvious from the code (e.g. don't write 'Returns `true` if...'), and don't describe the change you made or how the code used to work.

### Frontend & accessibility

- When designing frontend, always make it responsive (check on smaller screen sizes).
- Be mindful of how it will present on text-based browsers (e.g. lynx) and for screen readers.
- When creating a bunch of homogenous elements, implement them using `<ul>` and `<li>`, even if they are not rendered visually as a list.
- Do not overuse icons.
- Don't truncate text (CSS `truncate`, `…`, or otherwise) unless explicitly asked.
- In HEEx, don't let a link's text break onto its own line — a line break after the opening tag renders as a stray space (e.g. an underlined space before/after the link text). Keep the content between the opening tag's `>` and the closing `<` on one line: `<.link href={...}>Text</.link>`. If the formatter insists on wrapping it, add `phx-no-format` to the tag to suppress reformatting.

## Committing

- Before committing, run `mix lint.fix` (auto-fixes formatting + linting) and `mix test`. Fix lint errors; pre-existing TODO/FIXME tags can be ignored. In Claude Code, hooks in `.claude/settings.json` do this (`mix format` after each Elixir edit; `mix lint` and `mix test` before `git commit`, blocking on failure; skipped when only docs, CI, container or tooling files change; see `.claude/hooks/pre-commit-checks.sh`), so don't run them separately before committing.
- Migrations touch `structure.sql` — the root `ecto.migrate`/`ecto.rollback` aliases dump it in dev, so commit the result alongside the migration.

## Log papercuts

When you hit a small friction while working — a tool call that missed and had to be retried, a confusing or undocumented setup step, a flaky command, a stale cache, a misleading error, a non-obvious gotcha — log it to `PAPERCUTS.md` by appending an entry. One or two sentences: what you were doing → what got in the way (a guess at the cause/fix is a bonus). Do this proactively, in the moment, even though none of these are blocking — logged together they show where the repo needs sanding down.

**Only log friction that outlives your change**: after this commit lands, would the next person still trip on it? What you fixed, and your own mistakes along the way, are not papercuts. See the header of `PAPERCUTS.md` before appending.
