# App modes

Use this page to see how the two app modes work. You choose a mode first in onboarding, and you can change it later in Settings. Both modes read the same school systems from the same backend catalog, show the same screens and run the same add-school flow. They differ in one thing, the backbone that supplies the data: who signs you in, where your login is kept, and whether data rests on a server. The app hardcodes no school system.

```mermaid
flowchart LR
  subgraph account["Account mode"]
    direction TB
    AU(["You"]) -->|"sign in to Schuly"| AB["SchulyServer"]
    AB -->|"keeps a copy of your data"| ADB[("Schuly's database")]
  end

  subgraph private["Private mode"]
    direction TB
    PU(["You"]) -->|"sign in to your school"| PP[("Your phone<br/>holds the login")]
    PP -->|"sent with each request"| PB["SchulyServer<br/>passes it straight through"]
  end

  School[("Your school's system")]
  AB -->|"syncs in the background"| School
  PB -->|"reads live, stores nothing"| School
```

| | Account mode | Private mode |
| --- | --- | --- |
| Backbone | `AccountBackbone` | `PrivateBackbone` |
| Auth to Schuly | Schuly account bearer token | None |
| HTTP client | `ApiClient` (auth interceptor) | Clean `Dio`, anonymous endpoints only |
| Where data lives | Server side, in Postgres | On the device only |
| Backend role | Stores data and syncs in the background | Live stateless proxy, stores nothing |
| Linking | `/api/linking` through `LinkedAccountsController` | `PrivateLinkingApi`, from the catalog's `privateAuthStrategy` (`token` or `scrape`) |
| Push, cross-device sync, AI apps | Yes | No |

## Onboarding and switching

Onboarding asks for the mode first, after the intro slides: "Schuly account" (sync across devices, push notifications, AI apps) or "Private mode" (nothing stored on Schuly's servers, data only on this device, no push, no cross-device sync). The server URL is an "Advanced" option on that screen, collapsed by default. After the choice both paths run the same add-school flow (`runAddAccountFlow`, `LinkFlowScreen`); account mode signs in or registers first.

Settings > Mode switches to the other mode. It asks for confirmation in a sheet, then signs out through `Backbone.current.signOut()`, which removes what the old mode held, and continues in the other mode.

## The seam: `Backbone`

`Backbone.current` (`lib/services/backbone/school_backbone.dart`) is the only place the app mode matters. A `SchoolBackbone` provides:

- `capabilities`: what this mode offers (`BackboneCapability`: `push`, `crossDeviceSync`, `serverAccount`, `accountConsole`, `profilePicture`, `accountDeletion`, `dataExport`, `outlookCalendar`, `documents`, `teachers`, `reports`, `absences`).
- `linking`: the `LinkingApi` behind Schools & accounts and the add-school flow.
- `fetch()`: one `SchoolBundle` with every section.
- `reauthRequest()`, `signOut()`, `downloadDocument()`, `absenceTarget()`, `idCardTarget()`.

Screens ask `Backbone.current.can(BackboneCapability.x)` and show the same screen with the feature absent. They never check the mode. `test/guard/architecture_guard_test.dart` enforces this: only `lib/main.dart`, `lib/ui/core/ui/root_screen.dart` and `lib/services/backbone/*` may import `app_mode_service.dart`, and no new file may import Material or build a Material widget.

## Data

`SchoolDataService.refresh()` is the one refresh path for both modes. It asks the backbone for a `SchoolBundle` and merges it onto what it holds: a null section was unavailable this time and keeps its last value, and only a complete bundle is saved as the offline snapshot. A section in `SchoolBundle.notOffered` is different: the school system does not offer it at all (a scrape school gives no absences, reports or documents). The screen then says "Not offered by your school" instead of "No absences". The app decides this from the bundle, never from the name of a system.

## Reauth

When a school refuses the saved login, `Backbone.current.reauthRequest()` names the account that needs it. The dashboard shows a banner that opens the same link flow for that account. Account mode asks the server for the account's state. Private mode reacts to a refused fetch.

## The privacy notice

Both modes show the privacy notice once, and again when `Privacy:PolicyVersion` changes on the server. `RootScreen` resolves it before the dashboard mounts, so nothing shows behind it. The check waits a few seconds at most. If it fails or is slow, the app starts anyway. On a server with `SignUp:SwitzerlandOnly`, the user also confirms "I attend a school in Switzerland." Account mode records this on the server. Private mode has no server record, so it stores the version and time on the device and forgets them on sign-out.

## What private mode does on the device

- The app writes the school logins to the device keystore (`PrivateAccountStore`). A login leaves the device only when the app sends it to the school system through the backend's anonymous proxy endpoints.
- You can keep several schools on the device and switch between them; the active one feeds the app. Connecting, switching and removing use the same Schools & accounts screens as account mode. The device builds the steps from the login fields the catalog lists for your school.
  - `token`: a headless login creates a bearer token and a refreshable session.
  - `scrape`: the app sends the credentials again on each fetch.
- If your school uses a one-time code, the app stores its seed with the login. The **Authenticator** screen generates codes on the device.
- When a session expires, the app reconnects from the keystore without asking you to sign in. If the school refuses the login, the reauth banner asks for it again.
