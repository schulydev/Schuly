# Notes for Claude (and humans)

Minimal Flutter app. UI built with [Forui](https://forui.dev) (`FTheme` + `F*` widgets).

## Workflow rules (enforced)

- Never work on `main`. Create an issue (labeled) → branch `feature/<issue#>_PascalCase`
  or `fix/<issue#>_PascalCase` → PR (labeled) with `Closes #<issue>` → squash-merge +
  delete branch.
- Use **bun** as the package manager / task runner - never npm, npx, or node directly.
- Use CLI tooling whenever one exists (`gh issue create`, `gh pr create`, generators, etc.).
- No AI / Claude attribution in commits or PRs. Ever.
- No test plans in PRs. PR body is **Summary** + `Closes #<issue>` only.
- Commit subject: short imperative.
- PR labels: `bug`, `enhancement`, `feature`, `refactor`, `CI/CD`, `dependencies`, `documentation`.

## UI conventions

The look follows the web app (spartan "nova" dark tokens, Geist, radius 10). Tokens and the
six accents live in `lib/ui/core/theme/schuly_theme.dart` and are applied through
`FThemeData`, so use Forui's own widgets and let the theme style them; only draw custom
widgets where Forui has nothing (timeline, week lanes, grade dot line, ID card).

- Lists are `FTileGroup`s of `FTile`s (bordered card, hairlines between rows) under a
  section heading (`SectionHead` in `lib/ui/core/ui/kit.dart`).
- The accent (`context.tokens.ink`, `colors.primary`) marks only what is active. Status
  colours (good, warn, bad) and calendar colours never follow it.
- Icons only in the tab bar, on "Report absence", as chevrons on rows that open something,
  as check marks in steps and swatches, and on "Turn over". No icons on headings, tiles or
  ordinary rows. Lucide (`FIcons`) only, never Material icons or widgets.
- Every Home list shows at most `kHomeMaxItems` (3) items.
- Dialog-like flows are bottom sheets (`SchulySheet` in `lib/ui/core/ui/sheet.dart`).

## Code formatting

**Declaration signatures go on one line** - don't wrap a function / method / constructor parameter list across multiple lines, however long it gets. This applies to *declarations*, not call sites: leave call sites (widget trees, fluent / builder chains), collection literals, and multi-line conditionals (`if` / `for` / `while`) wrapped as they are.

## App modes (account vs private)

The app runs in one of two modes, chosen at the gate (`AppModeService`):

- **Account mode** - native sign-in against the Schuly server (`AuthService`, `/auth/*`) via `ApiClient`; data lives server-side
  and the backend syncs it. The normal flow.
- **Private / secure mode** - **no Schuly login**. Credentials live only in
  the device keystore (`PrivateAccountStore`); data is fetched live from the backend's
  **anonymous** stateless proxy endpoints with **clean `Dio`** clients
  (`TokenProxyClient`, `ScrapeProxyClient`) and never persisted server-side.

Both modes render the system picker + login forms from the backend catalog
(`GET /api/app/school-systems`) - systems, login fields, and stateless endpoint
paths are **never hardcoded** in the client. Private mode links schools through the same flow and screens as account mode:
`PrivateLinkingApi` (a `LinkingApi` behind `Backbone.current.linking`) builds the providers and steps from the catalog and branches on
`privateAuthStrategy` (`token` / `scrape`). `PrivateAccountStore` holds several schools and the active one.

Account mode links accounts through the generic `/api/linking` flow (`LinkedAccountsController`, `LinkFlowScreen`): providers, steps and capabilities come from the server, and no provider is named in the app.

Screens and non-backbone services never check the app mode: they ask `Backbone.current.can(BackboneCapability.x)` and show the same
screen with the feature absent. Only `lib/main.dart`, `root_screen.dart` and `lib/services/backbone/` may import `app_mode_service.dart`
(`test/guard/architecture_guard_test.dart` enforces it, and keeps Material imports from growing). Provider names always come from the
catalog or the linking provider list (`LinkedAccountsController.providerName`), and every user-facing string is localized (de + en);
code without a `BuildContext` uses `deviceStrings()`.

See `docs/architecture-modes.md` for the full diagram.

## Tasks (preferred)

All common workflows are wrapped as `package.json` scripts so they're invoked the
same way from any shell. Uses bun as the task runner - it doesn't pull in a Node
toolchain, just dispatches.

```sh
bun run dev               # flutter run --flavor dev
bun run prod              # flutter run --flavor prod
bun run analyze
bun run test
bun run format
bun run build:apk:dev     # release APK, dev flavor
bun run build:apk:prod
bun run build:ios
bun run install:dev       # build + install over current adb target
bun run install:prod
bun run apigen            # see "Regenerate API client" below
bun run apigen:local      # same, but against http://localhost:5033
bun run icons             # dart run flutter_launcher_icons
bun run clean             # flutter clean && pub get
```

Flavors: `dev` (`com.schuly.app.dev`, "Schuly DEV") and `prod` (`com.schuly.app`, "Schuly").

## Regenerate API client

The client at `lib/api/` is generated from [SchulyServer](https://github.com/schulydev/SchulyServer)'s
OpenAPI spec. `apigen` chains three steps in `package.json`:

1. `bunx openapi-generator-cli` against the live OpenAPI 3.0 spec (`/openapi/v1.json`)
2. `apigen:patch` rewrites `lib/api/pubspec.yaml`'s SDK constraint (the generator resets
   it to `>=2.18.0 <4.0.0`, which breaks the build because of a part-file language-version
   mismatch). Implemented as a `bun -e` one-liner so it runs identically on any shell.
3. `apigen:build` - `dart pub get` + `dart run build_runner build` inside `lib/api/`

`openapi.json` is gitignored - always regenerate from the running backend.

`lib/api/**` is excluded from `flutter analyze` (see `analysis_options.yaml`).

## App icons

Source: `assets/app_icon.png`. Regenerate with `bun run icons`.
