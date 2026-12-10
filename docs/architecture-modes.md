# App modes

Use this page to see how the two app modes differ. You choose a mode at the gate. Both modes read
the same school systems from the same backend catalog. They differ in who signs you in, where your
login is kept, and whether data rests on a server. The app hardcodes no school system.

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
| Auth to Schuly | Schuly account bearer token | None |
| HTTP client | `ApiClient` (auth interceptor) | Clean `Dio`, anonymous endpoints only |
| Where data lives | Server side, in Postgres | On the device only |
| Backend role | Stores data and syncs in the background | Live stateless proxy, stores nothing |
| Provider selection | Per connected account | Catalog `privateAuthStrategy` (`token` or `scrape`) |

## The privacy notice

Both modes show the privacy notice once, and again when `Privacy:PolicyVersion` changes on the server. On a server with `SignUp:SwitzerlandOnly`, the user also confirms "I attend a school in Switzerland." Account mode records this on the server. Private mode has no server record, so it stores the version and time on the device and forgets them on sign-out. If the check fails, the app starts anyway.

## What private mode does on the device

- The app writes the school login to the device keystore. The login leaves the device only when the
  app sends it to the school system through the backend's anonymous proxy endpoints.
- Connecting a school uses the same screens as account mode (Schools & accounts, add, switch, remove). The device builds the
  steps from the login fields the catalog lists for your school and follows the catalog's `privateAuthStrategy`:
  - `token`: a headless login creates a bearer token and a refreshable session.
  - `scrape`: the app sends the credentials again on each fetch.
- You can keep several schools on the device and switch between them; the active one feeds the app.
- If your school uses a one-time code, the app stores its seed with the login. The **Authenticator**
  screen generates codes on the device.
- When a session expires, the app reconnects from the keystore without asking you to sign in.
