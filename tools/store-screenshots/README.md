# Store screenshots

Takes the app screenshots on an Android emulator and frames them in a Pixel phone. The website uses the five framed images: `public/assets/schuly-{start,agenda,grades,absences,account}-page-v3.{png,webp}` in SchulyWebsite. The same raw shots, in English and German, make the store listing images in `tools/store-listing`.

The app runs against a fake API with made-up data (Mia Muster, Berufsfachschule Beispielstadt), so no real account or school is involved.

| File | What it does |
|---|---|
| `fake-api/server.ts` | Bun server that answers the app's `/auth` and `/api` calls with fixed data on port 5591 (`PORT=` to change). It accepts any sign-in. `EXTRAS=1` adds what the store shots leave out: Schulnetz approval fields on absences, a linked Microsoft account with an Outlook week, the other providers, a Microsoft sign-in button, a changeable profile picture, and pictures that answer 401 without a bearer token, as the server does. `MIN_APP_VERSION=3.6.0` asks older apps to update (`/api/app` names it, other calls answer 426); with `MIN_APP_VERSION_426_ONLY=1` only the 426 answers do. |
| `fake-api/avatar.py` | Draws the made-up profile picture `fake-api/static/mia.jpg` (already committed). |
| `capture.sh` | Emulator, build, sign-in, capture and framing steps. |
| `ui.sh` | Lists the on-screen elements, their labels and bounds, for when a label `capture.sh` looks for has changed. |
| `frame.py` | Puts a 1080×2400 screenshot into the Pixel 9 Pro XL device art and scales it to 660×1394. |
| `deviceart/` | The device art (`back.webp`, 100 kB) and its licence. |

## Prerequisites

- Bun.
- Flutter, as for building the app.
- The Android SDK with `sdkmanager`, `avdmanager`, `emulator` and `adb` on `PATH`, and hardware acceleration for the emulator.
- Python 3 with a virtual environment for the framing:

  ```sh
  cd tools/store-screenshots
  python -m venv .venv
  .venv/Scripts/pip install -r requirements.txt   # on macOS/Linux: .venv/bin/pip
  ```

- A bash shell. On Windows, use Git Bash.

## Regenerate

Run these from the repo root. Start the fake API in its own terminal and leave it running:

```sh
bun tools/store-screenshots/fake-api/server.ts
```

Then run the steps, all at once or one by one:

```sh
tools/store-screenshots/capture.sh all        # avd boot build prepare login shoot frame
tools/store-screenshots/capture.sh cleanup    # stop the emulator and delete the AVD
```

| Step | What it does |
|---|---|
| `avd` | Creates `SchulyShots_Pixel8_API35`: a Pixel 8 (1080×2400) with `system-images;android-35;google_apis;x86_64`, 2 GB RAM. The Google APIs image is needed because `adb root` must work to set the clock. |
| `boot` | Starts it on port 5580 (`emulator-5580`) with `-no-snapshot -gpu host -memory 2048` and waits for the boot to finish. |
| `build` | `flutter build apk --flavor dev --release --target-platform android-x64 --dart-define=BACKEND_BASE_URL=http://10.0.2.2:5591`. `10.0.2.2` is how the emulator reaches the host. It has to be the dev flavor, because the prod flavor blocks plain HTTP, and release mode, because a debug build draws Flutter's DEBUG ribbon on every screen. |
| `prepare` | Installs the APK, clears the app's data (sign-in, accent colour, theme), sets the app language to English, turns off automatic time, sets the timezone to Europe/Zurich, the clock to Fri 6.11.2026 09:41 and 24-hour format, turns dark mode on and enters the status bar demo mode. |
| `login` | Taps through onboarding (Schuly Cloud, Schuly account, I already have an account) and signs in as Mia Muster. |
| `shoot` | Sets the app language to `LOCALE`, restarts the app, then saves home, the timetable on Tue 10.11. (day view with the date carousel), grades, account and absences to `out/raw/*.png` (`out/raw-de/` with `LOCALE=de`) with `adb exec-out screencap`. Before each shot it resets the clock to 09:41, full Wi-Fi, no mobile signal and no notifications. |
| `frame` | Writes `out/framed/schuly-<page>-page-<SUFFIX>.png` and `.webp` (`SUFFIX=v3` by default; `out/framed-de/` with `LOCALE=de`). |

Copy `out/framed/*` to SchulyWebsite's `public/assets/`. If the images change, give them a new name suffix (`SUFFIX=v4`) and update the references, so that caches load the new ones. The hero phone image on the website is `out/raw/home-dark.png`; see SchulyWebsite's `tools/hero-images`.

Settings you can override with environment variables: `LOCALE` (`en`, the default, or `de`: the app language of the shots), `AVD`, `IMAGE`, `EMU_PORT` (use `EMU_PORT=5554` to run on an emulator that is already up, skipping `avd` and `boot`), `API_PORT`, `CLOCK` (`MMDDhhmmYYYY.ss`), `TT_DAY` (the timetable day's label, `November 10, 2026`), `SUFFIX`, `FLUTTER` (the flutter command), `OUT` and `PY`. `DRY_RUN=1` prints every command without running it.

`login` and `shoot` don't tap fixed coordinates: they read the screen with `uiautomator dump` and tap the element whose text or label matches, such as `Next`, `Continue` or the bottom navigation's `Home`, `Timetable`, `Grades`, `Absences` and `Account`. `login` only works in English, which `prepare` sets; `shoot` knows the tab and day labels in English and German. For the German shots of an emulator that is already signed in, run `LOCALE=de tools/store-screenshots/capture.sh shoot frame`. If a step stops with `not on screen`, run `EMU_PORT=5554 tools/store-screenshots/ui.sh` to see the labels and update the one in `capture.sh`. Each dump can take up to 10 s, so `login` and `shoot` take a few minutes. To frame a single screenshot by hand, run `python frame.py <shot.png> <out.png> <out.webp>`.

## Private mode

The fake API also serves the anonymous stateless endpoints of private mode, with the same made-up data as account mode. Start it, choose "Private mode" in the app (the server URL sits under "Advanced": `http://10.0.2.2:5591` on an emulator) and add a school. The account-mode store shots are unaffected.

| System key | Name | Strategy | Stateless path | Fields |
|---|---|---|---|---|
| `demo-token` | Beispielportal | `token` | `/api/plugins/demo-token/stateless` | school URL, username, password |
| `demo-scrape` | Beispielschule Web | `scrape` | `/api/plugins/demo-scrape/stateless` | school URL, username, password |

- **Credentials**: any username with the password `demo` signs in. Any other password answers `401 {"code":"login_failed"}`.
- **Token system**: `POST login`, `POST refresh`, `GET userinfo`, `grades` (with `classAverage`), `exams`, `absences`, `agenda` (teachers "Anna Beispiel, Marco Muster"), `semester-reports`, `documents`, `documents/download?id=doc-1` (a small PDF), `absences/reported`, `absences/reasons`, `POST`/`DELETE absences` (report and withdraw) and `student-id-card`. Data calls need an `X-Plugin-Token` that starts with `demo-token-`.
- **Scrape system**: `POST data` only (user info, grades, exams, agenda). It has no absences, reports or documents, like the real OdA Org system.
- `EXPIRE_PRIVATE=1` makes every private data call answer `401 {"code":"signin_expired"}` and refresh fail, to see the "Sign in again" banner. `RATE_LIMIT=1` makes every 5th private data call answer `429` with `Retry-After: 2`, to test the backoff.
- Both switches can be flipped while the server runs: `GET /__fake/expire?on=1|0` and `GET /__fake/rate?on=1|0`.

```sh
EXPIRE_PRIVATE=1 RATE_LIMIT=1 bun tools/store-screenshots/fake-api/server.ts
```

## Licences

- `deviceart/back.webp` is the Pixel 9 Pro XL device art from the Android Open Source Project / Android Studio, under the Apache License 2.0 (`deviceart/LICENSE.txt`). `frame.py` shortens the frame to the screenshot's aspect ratio. SchulyWebsite credits it in `CREDITS.txt`.
- The fake data and `static/mia.jpg` are made up for these screenshots.
