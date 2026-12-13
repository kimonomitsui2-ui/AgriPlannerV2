# Tester Setup Guide — Agri Planner (sandbox)

This guide gets a tester running the **sandbox** version of the app against a
local PocketBase backend on port **8091**. The sandbox is the workspace clone
(`C:\Users\thebl\agri_planner_v2`) — it has extra features (sales, health log,
FCR analytics, sell-vs-hold, notifications, offline mode) that the live build
does not have yet.

> Android package: `com.agriplanner.swineplanner_dev` (build `1.2.4+11`) — this is
> a *separate* app, safe to install next to the main live app.
>
> Accounts, addresses and the current APK checksum: see
> [`CREDENTIALS.md`](CREDENTIALS.md).

---

## 1. Start the backend

1. Open a PowerShell window.
2. Go to the backend folder:
   ```powershell
   cd C:\Users\thebl\agri_planner_v2\backend
   ```
3. Start PocketBase on the sandbox port:
   ```powershell
   .\pocketbase.exe serve --http=0.0.0.0:8091
   ```
4. Verify health — open `http://127.0.0.1:8091/api/health` in a browser; you
   should see `{"code":200}`.

Firewall prompt: if Windows asks to allow `pocketbase.exe` on the network,
**allow it on Private + Public networks** — phones on the hotspot need it.

## 2. Test accounts (sandbox)

Kept here for convenience; [`CREDENTIALS.md`](CREDENTIALS.md) is the canonical
copy and also lists the endpoints and the current APK.

| Role | Email | Password |
| --- | --- | --- |
| Demo hog farmer (recommended) | `demo@agri.test` | `<demo-password>` |
| Admin (console-only, no farm) | `owner@agri.test` | `<admin-password>` |
| Second admin (for the console test) | `second.admin@agri.test` | `<second-admin-password>` |
| PocketBase superuser (backend admin UI) | `admin@agri.test` | `<superuser-password>` |

> The PocketBase **superuser** is a separate thing from an app **admin**: the
> superuser only exists in the backend admin UI (`/_/`), while an app admin
> signs in to the app and sees the Admin Console instead of the farm dashboard.
> Sign-up from the app always creates a hog farmer (`user`); only an admin can
> register another admin, from Settings-like Admin Console.

The demo account already has seeded data: 4 hogs (incl. a breeder), feed
types + stock movements, growth records, breeding events, expenses, budgets,
**sales**, **health events**, market prices, and news for
`western visayas|negros occidental|escalante` (farm `Alfonso Hog Farm`).

## 3. Run the app

### Option A — Chrome / desktop (quickest)
```powershell
cd C:\Users\thebl\agri_planner_v2\app
flutter run -d chrome
```
or run the Windows desktop build with `flutter run -d windows`<sup>1</sup>.
The default server URL is already `http://127.0.0.1:8091`, so the app connects
on first login.

### Option B — Android phone over the PC hotspot
1. Confirm the app that contains the sandbox build. Build the APK once:
   ```powershell
   cd C:\Users\thebl\agri_planner_v2\app
   flutter build apk --release
   ```
   APK output: `build\app\outputs\flutter-apk\app-release.apk`.
2. Share/install that APK on the tester phone (allow unknown sources).
3. Connect the phone to the PC hotspot (`192.168.137.1`).
4. **No server setup needed** — the released APK has
   `http://192.168.137.1:8091` compiled in via `--dart-define`, so it connects
   to the hotspot automatically. (Only a build made *without* that
   `--dart-define` falls back to `http://10.0.2.2:8091`, an emulator-only
   alias. If your build needs it, tap the **Server:** row on the login screen,
   choose **Connect to your farm server**, enter `http://192.168.137.1:8091`,
   then **Save & connect**.)
5. Sign in with the demo account.

> If port 8091 is blocked on the hotspot, allow it:
> ```powershell
> New-NetFirewallRule -DisplayName "Spine PB 8091" -Direction Inbound -Protocol TCP -LocalPort 8091 -Action Allow
> ```

### Option C — Web build served from PocketBase (PWA)
```powershell
cd C:\Users\thebl\agri_planner_v2\app
flutter build web
Copy-Item -Recurse -Force .\build\web\* ..\backend\pb_public\
```
Then open `http://127.0.0.1:8091/` (same origin as the API → no CORS setup).
The web build is a PWA: in Chrome click the install icon in the address bar.

## 4. Smoke checklist

1. Log in with the demo account → dashboard shows stats + Analytics Report card.
2. Livestock → add / edit / delete a hog; open a hog → **Health log** tab.
3. Feed → record a stock movement in/out → balance updates.
4. Breeding → add a breeding event.
5. Finances → **Sales** tab: add a sale with a hog + income/expense chart.
6. More → Analytics: check the **Feed conversion (FCR)** chart.
7. Home: the **Sell now or keep growing?** card appears when active hog has
   a weight and a price exists.
8. Settings → **Reminders & notifications**: toggle on, set a time, tap
   **Send test reminder**.
9. Duplicate whatever was seeded. Kill/disconnect the network → News & Trends
   shows the amber **Offline** banner with the last downloaded data; the app
   still opens.
10. Auto-check: run the E2E smoke script:
    ```powershell
    powershell -ExecutionPolicy Bypass -File tools\live_e2e.ps1
    ```

## 5. Getting a snapshot back

Before/after a test round:
```powershell
powershell -ExecutionPolicy Bypass -File tools\backup_pb.ps1
```
Produces `backend\pb_backup_<timestamp>\` — replace `backend\pb_data` and
restart the server to restore.

---

<sup>1</sup> Desktop needs the timezone/notification plugins, which work on
Windows; reminders fire only while the app runs (local notifications).