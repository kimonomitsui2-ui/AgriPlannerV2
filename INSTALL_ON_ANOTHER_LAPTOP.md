# Installing Agri Planner (server + database) on another laptop

This package is a **complete, self-contained PocketBase server** — binary, schema,
hooks, web UI and the live database are all inside. It needs **no installer, no
database engine, no internet connection** and nothing to import. Unzip it and
run it.

Verified against PocketBase **0.40.4** on Windows. Everything here was tested on
the machine the package was built from.

---

## 0. What is in the box

```
agri-planner\
├─ backend\
│  ├─ pocketbase.exe        the whole server (31.9 MB, no install)
│  ├─ pb_data\              THE DATABASE — farms, hogs, users, passwords
│  ├─ pb_migrations\        schema history (applied automatically on start)
│  ├─ pb_hooks\             role rules + news/trends endpoints
│  └─ pb_public\            the web app (open in any browser)
├─ app\                     Flutter source (only needed if you rebuild the APK)
├─ apk\agri-planner-v16.apk the phone app
├─ tools\                   helper scripts (backup, seed, e2e, role fix)
├─ start_server.cmd         double-click to run the server
├─ backup_database.ps1      safe database backup (stops server, copies, restarts)
├─ CREDENTIALS.md           all accounts + endpoints
└─ *.md                     docs
```

> **This package contains real credentials and real data.** The accounts and
> their passwords travel inside `pb_data`. Read `CREDENTIALS.md` and change the
> passwords (admin UI → Collections → `users`, and `/_/` → superuser) before
> letting anyone else use the laptop.

---

## 1. Prerequisites

- **Windows 10 or 11, 64-bit.** `pocketbase.exe` is a Windows x64 build. For
  macOS/Linux, download the matching 0.40.4 binary from
  <https://github.com/pocketbase/pocketbase/releases> — `pb_data`,
  `pb_migrations` and `pb_hooks` are portable across platforms; only the
  binary changes.
- **Port 8091 free.** Check with:
  ```powershell
  Get-NetTCPConnection -LocalPort 8091 -State Listen -ErrorAction SilentlyContinue
  ```
  No output means it's free. If something else holds it, see §7.
- No admin rights needed to run the server. Admin rights are only needed for the
  firewall rule in §4 and the autostart task in §6.

---

## 2. Unzip

Extract the whole folder to a short, stable path, e.g.:

```
C:\AgriPlanner\
```

Rules that matter:

- **Keep `backend\pb_data` next to `backend\pocketbase.exe`.** PocketBase finds
  its database by walking up from the executable; splitting them gives you an
  empty app with no users.
- **Do not rename `pb_data`** and do not delete `pb_migrations` — the migrations
  are how PocketBase verifies the schema matches the data.
- Avoid `OneDrive` / `Documents` sync folders. Sync clients lock SQLite files
  and cause "database is locked" errors.

---

## 3. Start the server

Double-click **`start_server.cmd`**.

Equivalent command, if you prefer a terminal:

```powershell
cd C:\AgriPlanner\backend
.\pocketbase.exe serve --http=0.0.0.0:8091
```

`0.0.0.0` (not `127.0.0.1`) is required: it makes the server listen on the LAN
so a phone can reach it. Loopback-only would restrict it to this laptop.

First start takes **5–10 seconds** (migrations are applied). You will see:

```
Server started at http://0.0.0.0:8091
REST API:  http://0.0.0.0:8091/api/
Dashboard: http://0.0.0.0:8091/_/
```

**Closing the window stops the server.** Leave it open while testing, or use §6
to run it in the background at logon.

### Verify

In a browser on the same laptop:

| URL | Expected |
| --- | --- |
| <http://127.0.0.1:8091/api/health> | `{"code":200,"message":"API is healthy...","data":{}}` |
| <http://127.0.0.1:8091/_/> | PocketBase admin login |
| <http://127.0.0.1:8091/> | Agri Planner web app |

Migrations are automatic. **Do not import a `.sql` file** — there is nothing to
import; `pb_data` already *is* the database.

---

## 4. Let the phone reach it

### 4a. Find this laptop's LAN address

```powershell
Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
  Select-Object IPAddress, InterfaceAlias
```

Take the address of the Wi-Fi/Ethernet adapter that is on the **same network as
the phone** (ignore VirtualBox/Hyper-V adapters such as `192.168.56.1`).

Sanity check from the phone's browser first:
`http://<that-ip>:8091/api/health` → must return `{"code":200...}`.

### 4b. Open the firewall (once, needs admin)

```powershell
New-NetFirewallRule -DisplayName "Agri Planner PocketBase 8091" `
  -Direction Inbound -Protocol TCP -LocalPort 8091 -Action Allow -Profile Any
```

If the phone times out but the laptop works, this is almost always the cause.

### 4c. Point the app at the new laptop

The packaged APK has `http://192.168.137.1:8091` compiled in — that was the
**old** machine's hotspot address and **will not exist here**. Two ways forward:

- **No rebuild (works now):** in the app, go to the server row →
  **Connect to your farm server** → enter `http://<new-ip>:8091` → **Save &
  sign in again**.
- **Rebuild for a permanent default:**
  ```powershell
  cd C:\AgriPlanner\app
  flutter build apk --release --dart-define=DEFAULT_SERVER_URL=http://<new-ip>:8091
  ```

> The address changes whenever the laptop joins a different network. A static
> IP reservation on the router avoids re-pointing the app every time.

---

## 5. Accounts

They are already in `pb_data` — **do not create them again**. Full list and
endpoints are in `CREDENTIALS.md`. The essentials:

| Account | Password | Role |
| --- | --- | --- |
| `admin@agri.test` | `<superuser-password>` | PocketBase superuser (`/_/` only) |
| `owner@agri.test` | `<admin-password>` | farm admin |
| `demo@agri.test` | `<demo-password>` | hog farmer (demo farm) |
| `second.admin@agri.test` | `<second-admin-password>` | farm admin |

The demo farm is **Alfonso Hog Farm** (Western Visayas / Negros Occidental /
Escalante) with hogs `BR-207`, `B-101`, `PK-001`, `DL-001`.

---

## 6. Keep it running (optional but recommended)

Running it from a window means it dies when the window closes. Register it as a
logon task that restarts on failure:

```powershell
$exe = 'C:\AgriPlanner\backend\pocketbase.exe'
$dir = 'C:\AgriPlanner\backend'
$action = New-ScheduledTaskAction -Execute $exe -Argument 'serve --http=0.0.0.0:8091' -WorkingDirectory $dir
$trigger = New-ScheduledTaskTrigger -AtLogOn
$settings = New-ScheduledTaskSettingsSet -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'AgriPlannerPocketBase' -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest -Force
Start-ScheduledTask -TaskName 'AgriPlannerPocketBase'
```

Manage it later with `Start-ScheduledTask` / `Stop-ScheduledTask` /
`Unregister-ScheduledTask -TaskName AgriPlannerPocketBase`.

> PocketBase on the build machine was killed 10 times with **no shutdown line
> and no Windows error** — consistent with the console being closed or the
> process tree being torn down, not a crash. A background task avoids that
> entirely.

---

## 7. Backups and restore

### Back up (safe, consistent)

```powershell
cd C:\AgriPlanner
powershell -ExecutionPolicy Bypass -File .\backup_database.ps1
```

It stops the server, copies `pb_data` to `pb_backup_<date>`, restarts, and
zips the result. **Never back up by copying `pb_data` while the server is
running** — SQLite's `-wal`/`-shm` files can be captured mid-write and the
copy may not open.

### Restore into this or another laptop

1. Stop the server (`Stop-Process -Name pocketbase` or close the window).
2. Delete `backend\pb_data`.
3. Copy the `pb_data` folder from the backup **into `backend\`**.
4. Start the server and open `/api/health`.

Nothing else needs restoring — schema, hooks and accounts all live inside
`pb_data`, and `pb_migrations` re-verifies it on start.

### If you change the port

Change it in **both** places or the app will not connect:

```powershell
.\pocketbase.exe serve --http=0.0.0.0:8092
flutter build apk --release --dart-define=DEFAULT_SERVER_URL=http://<ip>:8092
```

Then update the firewall rule (`Set-NetFirewallRule`) and any phone already
pointed at 8091.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| Double-click flashes and closes | Port already in use, or antivirus blocked the exe. Run `start_server.cmd` from a terminal to read the error. |
| `address already in use` | Another PocketBase instance is running: `Get-Process pocketbase \| Stop-Process -Force`, or choose a different port (§7). |
| `database is locked` | Two instances on the same `pb_data`, or a cloud-sync client (OneDrive/Dropbox) holding files. Close both. |
| Browser works, phone times out | Firewall (§4b), or phone on a different network/hotspot. Test the phone's browser against `<ip>:8091/api/health`. |
| App says "cannot reach server" but browser is fine | The app is still pointed at `192.168.137.1:8091`. Use **Connect to your farm server** (§4c). |
| Web UI loads then shows no data from another device | The bundled web build defaults to `127.0.0.1:8091`. Open the web UI **on the server laptop**, or point it via the in-app server dialog. |
| Logged out on every restart | Normal only if `pb_data` is missing/quarantined — accounts live there. Confirm `backend\pb_data\data.db` exists and is not 0 bytes. |
| Admin UI login rejected | You are entering a farm account at `/_/`. That page needs the **superuser** (`admin@agri.test`). |
| Everything 404s under `/api/` | Wrong binary version. Use PocketBase **0.40.4**, matching the data. |
| New laptop has a different IP every day | Set a DHCP reservation on the router, or rebuild the APK with a hostname. |
