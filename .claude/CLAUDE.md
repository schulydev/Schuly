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

The look follows schuly.dev: near-black page, faint cards with a hairline, Geist, round controls, white primary buttons
and a blue accent. Tokens and the accents live in `lib/ui/core/theme/schuly_theme.dart` and are applied through
`FThemeData`, so use Forui's own widgets and let the theme style them; only draw custom widgets where Forui has nothing
(grade chart, timeline, day strip, tab bar, ID card). Shared pieces are in `lib/ui/core/ui/kit.dart`.

- A page starts with `PageTitle`: the title, and below it, as large but dimmed, what the page shows. Where that can be
  changed (the semester) the second line is the picker.
- Page actions are `BarButton`s in the top bar. Content scrolls under the top bar and the tab bar and fades out there
  (`EdgeFade`); no borders between bars and content. `MediaQuery.padding` tells a page how much is covered.
- Lists are `FTileGroup`s of `FTile`s under a `SectionHead`.
- Grades sit on one shared line (`GradeChart`, `GradeScale`): a 4 is on the same spot in every row, dot size is the weight.
- The accent (`context.tokens.ink`, `colors.primary`) marks only what is active. Status colours (good, warn, bad) and
  calendar colours never follow it.
- Lucide icons (`FLucideIcons`) only, and only where they do something: tab bar, page actions, chevrons on rows that open
  something, check marks.
- Every Home list shows at most `kHomeMaxItems` (3) items.
- Dialog-like flows are bottom sheets (`SchulySheet` in `lib/ui/core/ui/sheet.dart`, `confirmSheet` for a question).
- Motion comes from `lib/ui/core/ui/motion.dart` (one curve, three speeds) and always goes through it, so it stops when
  the system asks for reduced motion. Moving things show where something comes from or goes to.

## Home screen widgets

- The app saves one JSON snapshot (`lib/services/widgets/`); the native side works out what "now" is.
- Android (`android/.../widgets/`): every widget is drawn by hand for its exact size (`Pen`, one tinted mask per colour, so a theme switch
  recolours it at once) and shown through plain `RemoteViews`. `PRESETS` in `Config.kt` lists the entries of the launcher's widget list, `Config`
  every setting. A view has to look right from one cell (60 to 110 dp wide, 80 to 145 tall) up to a full page.
- The settings of a widget are the Flutter screen in `lib/ui/widgets_config/`, opened by `WidgetConfigActivity` over the wallpaper. Its previews are
  drawn by the native side, so they are what gets placed.
- Look at sizes with the dev-only `WidgetShotActivity`; it also writes the preview pictures (`--ez previews true`).

## Code formatting

**Declaration signatures go on one line** - don't wrap a function / method / constructor parameter list across multiple lines, however long it gets. This applies to *declarations*, not call sites: leave call sites (widget trees, fluent / builder chains), collection literals, and multi-line conditionals (`if` / `for` / `while`) wrapped as they are.

## App modes (account vs private)

One app, two **backbones**. The mode is chosen first in onboarding ("Schuly account" or "Private mode"; the server URL is a collapsed
"Advanced" option on that screen) and changed later in Settings > Mode, which signs out through `Backbone.current.signOut()` after a
confirm `SchulySheet`. Everything above the backbone is the same: same screens, same add-school flow, same data model.

- **Account backbone** (`AccountBackbone`) - native sign-in against the Schuly server (`AuthService`, `/auth/*`) via `ApiClient`; schools
  are linked through the generic `/api/linking` flow (`LinkedAccountsController`); data lives server-side and the backend syncs it.
- **Private backbone** (`PrivateBackbone`) - **no Schuly login**. Credentials live only in the device keystore (`PrivateAccountStore`,
  several schools plus the active one; `PrivateLinkedAccountStore`); data is fetched live from the backend's **anonymous** stateless proxy
  endpoints with **clean `Dio`** clients (`TokenProxyClient`, `ScrapeProxyClient`) and never persisted server-side. Nothing is stored on the server.

`Backbone.current` (`lib/services/backbone/school_backbone.dart`) is the only seam. A `SchoolBackbone` provides: `capabilities`, `linking`
(a `LinkingApi`), `fetch()` (a `SchoolBundle`), `reauthRequest()`, `signOut()`, `downloadDocument()`, `absenceTarget()`, `idCardTarget()`.

- **Capabilities** (`BackboneCapability`: push, crossDeviceSync, serverAccount, accountConsole, profilePicture, accountDeletion, dataExport,
  outlookCalendar, documents, teachers, reports, absences) drive what shows. Screens and non-backbone services never check the app mode:
  they ask `Backbone.current.can(BackboneCapability.x)` and show the same screen with the feature absent.
- **Unified linking**: both modes link schools through `runAddAccountFlow` / `LinkFlowScreen`. `PrivateLinkingApi` builds the providers and
  steps from the backend catalog (`GET /api/app/school-systems`) and branches on `privateAuthStrategy` (`token` / `scrape`). No school
  system is hardcoded; provider names come from the catalog or `LinkedAccountsController.providerName`.
- **Data**: `SchoolDataService.refresh()` is the one refresh path; it merges a partial `SchoolBundle` onto what it holds. A null section was
  unavailable this time; a section in `SchoolBundle.notOffered` is empty by design (the school system does not offer it, e.g. absences for
  a scrape school), and the screen says "Not offered by your school" instead of "no absences". Never name a system to decide this.
- **Reauth**: when a school login is refused, `Backbone.reauthRequest()` points at the account and the dashboard shows a banner that
  reopens the same link flow for it (private: from the keystore credentials).
- **Privacy notice**: resolved in `RootScreen` before the dashboard mounts, in both modes (recorded on the server in account mode, on the
  device in private mode).

Guard tests (`test/guard/architecture_guard_test.dart`): only `lib/main.dart`, `lib/ui/core/ui/root_screen.dart` and `lib/services/backbone/*`
may import `app_mode_service.dart`; no new file may import Material or build a Material widget. Every user-facing string is localized
(de + en); code without a `BuildContext` uses `deviceStrings()`.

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
