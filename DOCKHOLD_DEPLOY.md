# Dockhold deployment (Agri Planner backend)

Deploy this repository's **PocketBase backend** to a public HTTPS URL with the
Dockhold CLI, then bake that URL into the Android release APK.

> The APK is the client for public/farmer use. The web build in
> `backend/pb_public` is kept for local testing and for opening the backend in
> a browser; deploying from this folder serves both the API and that web build.

## Prerequisites

- Node.js 18 or newer.
- A Dockhold account (free plan is enough: 256 MB app + 10 GB app storage).
- On this Windows machine PowerShell blocks `npm.ps1`/`npx.ps1`. Use
  `npx.cmd`, or run the commands through `cmd /c`:

```powershell
npx.cmd --version
```

## 1. Sign in once

```powershell
npx.cmd dockhold login
```

Approve in the browser tab. On a headless machine use
`npx.cmd dockhold login --token` and paste an API token.

## 2. Deploy the folder

Run from the repository root (`C:\Users\thebl\agri_planner_v2`):

```powershell
npx.cmd dockhold deploy
```

The local `.dockhold/app.json` (gitignored) binds this folder to the existing
Dockhold app **`agriplanner`**, so a deploy updates that app in place rather than
creating another one. Its URL is `https://agriplanner-a1ab58.dockhold.app`.

The root `Dockerfile` downloads the pinned PocketBase 0.40.4 Linux binary,
copies `backend/pb_hooks`, `backend/pb_migrations`, `backend/pb_public`, and
runs `entrypoint.sh`. `.dockholdignore` keeps `app/`, builds, APKs and local
tooling out of the upload.

The CLI packs the folder, uploads it, builds, and waits until the app is live,
then prints the URL again:

```
https://agriplanner-a1ab58.dockhold.app
```

## 3. Configure the app in the dashboard

Open <https://app.dockhold.eu/dashboard> → the new app.

1. **Size:** keep **256 MB**.
2. **App storage:** **10 GB is already enabled** on this app (set 2026-12-13).
   PocketBase keeps `pb_data` under `/data` (`DATA_DIR`); without storage the
   entrypoint refuses to start and the deploy fails with
   `This app keeps its data on App storage...`.
3. **Variables → New secret:** add both. The CLI sign-in and `npx dockhold mcp`
   bridge **never carry the secrets scope**, so `npx dockhold deploy
   --env ...` cannot do this; it has to be the dashboard (or a dashboard API
   token with *Also allow writing secrets*). Use these exact env var names:

   | Env var name | Value |
   | --- | --- |
   | `PB_ADMIN_EMAIL` | a superuser email you own |
   | `PB_ADMIN_PASSWORD` | a new strong password, 8–71 chars |

   For a publicly reachable server do **not** reuse the sandbox superuser from
   `CREDENTIALS.md`: that value has been written in plain text on development
   machines. Create fresh values here; keep them in your password manager and
   in `CREDENTIALS.md` only if that file stays private.

   `entrypoint.sh` creates/updates that superuser before PocketBase starts
   listening, so the setup page cannot be claimed by anyone else. Without
   both, the app crash-loops with
   `PB_ADMIN_EMAIL and PB_ADMIN_PASSWORD are missing or empty`.
4. Optional: set `PB_ORIGINS` to a comma-separated allow-list if the API should
   reject browser calls from other origins. Unset means any origin.
5. Press **Save & restart** (the app restarts once per new secret; it is safe
   to add both, then restart).

## 4. Verify the public server

```powershell
Invoke-WebRequest -UseBasicParsing https://agriplanner-a1ab58.dockhold.app/api/health
```

Expected: `{"message":"API is healthy.","code":200,...}`. The admin panel is at
`https://agriplanner-a1ab58.dockhold.app/_/`.

A fresh server starts with an empty `pb_data`; the migrations in
`backend/pb_migrations` run automatically.

Do **not** restore a full sandbox backup on a public host: a PocketBase backup
is the whole database, including every test account and the sandbox superuser.
To publish only the demo tenant, copy it over the API as the demo account:

```powershell
powershell -ExecutionPolicy Bypass -File tools\copy_demo_tenant.ps1 `
  -Target https://agriplanner-a1ab58.dockhold.app
```

That copies one farm, its pigs/records/feed types and nothing else. Then run
the same calls the app makes:

```powershell
powershell -ExecutionPolicy Bypass -File tools\smoke_test_public.ps1 `
  -Server https://agriplanner-a1ab58.dockhold.app
```

### First in-app admin account

PocketBase's superuser (`/_/`) is not the same as the app's farmer/admin
account. On a fresh database, create the first app admin with the bootstrap
helper (the superuser password is the `PB_ADMIN_PASSWORD` secret from the
Dockhold dashboard). The password must be 8+ chars with an uppercase letter, a
number and a **special character**, and must not match another account
(`Password needs unique + 8+ chars + uppercase + number + special.`):

```powershell
powershell -ExecutionPolicy Bypass -File tools\set_admin_role.ps1 `
  -Server https://agriplanner-a1ab58.dockhold.app `
  -SuperuserEmail '<PB_ADMIN_EMAIL>' -SuperuserPassword '<PB_ADMIN_PASSWORD>' `
  -Email '<first app admin email>' -Password '<strong password>' -Name 'System Owner'
```

After that, that account can create further admins from the in-app Admin
Console.

## 5. Build the APK with the public URL embedded

The URL must be the Dockhold app origin (no trailing slash), for example:

```powershell
cd app
flutter build apk --release --dart-define=DEFAULT_SERVER_URL=https://agriplanner-a1ab58.dockhold.app
```

The APK then ignores any cached LAN URL and never runs LAN discovery.

Record the artifact:

```powershell
Get-FileHash .\build\app\outputs\flutter-apk\app-release.apk -Algorithm SHA256
Get-Item .\build\app\outputs\flutter-apk\app-release.apk | Select-Object Length
```

Built on 2026-12-13 for this URL:

- `builds/AgriPlanner-v1.2.22+31-dockhold-agriplanner-20261213.apk`
- version `1.2.22+31`, **62,174,116 bytes**
- SHA256 `35B1EB3CA2F1717925EB9E59C152AACFD881276EB967D014A1E77C365D4FA666`

Upload the APK as a GitHub Release / Dockhold artifact — never commit it.

## Update an existing app

Change the code, then rerun `npx.cmd dockhold deploy` from the same folder.
The same app and URL are updated in place. A new APK is only needed when the
embedded URL changes or when app code changes.

## Notes

- `npx.cmd dockhold list` shows the app; `npx.cmd dockhold logs` streams logs.
- App storage is single-copy and stops briefly during a deploy. PocketBase
  flushes on `SIGTERM`, which the platform delivers to the entrypoint process.
- App storage is **not** a backup. Take regular PocketBase backups from
  `/_/` → Settings → Backups, or with an app-admin token:
  `POST /api/agri/backups`, then
  `GET /api/agri/backups/{name}/download`. The native
  `/api/backups/{key}` download returned `403` on this deployment.
- A known-good restore point from the first live setup is
  `C:\Users\thebl\backups\agriplanner-live-20261213.zip` (262,458 bytes,
  SHA256 `82245850735EB4D4EADE55FF4773B6CBF82A3A3ADEA92E64868B1DF708251A76`).
- Do not put `PB_ADMIN_PASSWORD` or any other secret in a plain variable or in
  the repository; use the dashboard Secrets list.
