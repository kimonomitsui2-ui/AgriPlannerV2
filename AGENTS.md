# AGENTS.md — Guidelines for AI coding agents in this repo

## Before you start

1. Read this file.
2. Read `CHANGELOG.md` and `TODO.md` **first** to learn where the system stands.
3. If any `CHANGELOG.md` entry is marked ⚠️ **INTERRUPTED**, resume exactly where it left off (see `TODO.md` → "Active / interrupted work").
4. Treat `TODO.md` statuses as a hint, not truth — confirm against the actual code.

## While working

- **Update `CHANGELOG.md` after every major change** (new feature, bug fix, breaking change, or doc milestone). Add one dated entry per session with the opencode session id.
- Keep `TODO.md` statuses current as you go; check items off and move interrupted work to 🔄.

## Project layout

- `app/` — Flutter client.
  - `lib/` — source (`screens/`, `services/`, `models/`, `core/`, `widgets/`)
  - `test/` — widget tests (`cycle1_auth_test.dart` … `cycle6_news_test.dart`, `forecast_test.dart`)
- `backend/` — PocketBase.
  - `pb_hooks/` — `news.pb.js` + `lib/news.js`
  - `pb_migrations/` — schema + news migrations
  - `pocketbase.exe`
- `app/assets/ph_locations.json` — PH region/province/city data (must stay valid UTF-8).
- `CHANGELOG.md`, `TODO.md` — session-recoverable status docs (maintain these).

## Environment notes

- Windows machine; shell is PowerShell.
- ⚠️ On Windows, PocketBase does NOT hot-reload `pb_hooks/` — edit then restart `pocketbase.exe`.
- App targets `http://127.0.0.1:8090` (backend) by default.

## Verification

- Run in `app/`: `flutter analyze` and `flutter test`.
- Backend smoke test: `GET http://127.0.0.1:8090/api/health`.