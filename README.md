# Missing Beat — initial Flutter source (0.1)
This is a local-first development starter, not a release binary. Includes 22 manually curated song-title puzzles, local duel, solo, hangman, categories, difficulty, hints and scoring. No recordings or lyrics. Name and content rights require review.

## Run
Install Flutter stable and platform tooling (Xcode on macOS for iOS, Android SDK for Android). From this directory run:

    flutter create --platforms=android,ios --project-name missing_beat .
    flutter pub get
    flutter test
    flutter run

Platform scaffolding is not included; Flutter generates it. Check that generated files preserve lib/main.dart and pubspec.yaml. Flutter/Dart were unavailable in the authoring environment, so compilation and tests have not been run.

## Before commercial release
Implement server-authoritative multiplayer and clocks, authentication, reconnect and abuse protection; expand and verify the question catalogue with provenance; persist profiles and rankings; implement privacy and account deletion; add store billing and ads with consent; verify name and trademark; test accessibility, lifecycle and device layouts; create store assets and conduct beta testing. Developer accounts and signing are required. Current timers are local and not suitable for ranked online matches. No real payments, accounts, ads or network services are included.

## Version 0.2 — multiplayer engine foundation
`server/engine.mjs` contains a server-side match state machine with elapsed-time accounting, turn validation, answer checking, penalties and answer-free public snapshots. Run `node --test server/engine.test.mjs` with Node 22. The caller must supply trusted monotonic server timestamps and authenticated player identities. No network transport, rooms, authentication, persistence or Flutter integration yet. The small deck cycles; production needs a larger non-repeating question pool.

## v0.3: private multiplayer HTTP API
Run `node server/api.mjs` (Node 22). POST `/rooms` creates a room and player token; POST `/rooms/{id}/join` joins as player two. GET `/rooms/{id}` with `Authorization: Bearer TOKEN` returns waiting or match state. POST `/rooms/{id}/act` with the same header and JSON `{action:"answer",value:"...",revision:0}` or `{action:"pass",revision:0}` submits a move. Use the latest revision from state. Poll state for clock and opponent updates. Run `node --test server/*.test.mjs` to test. Room IDs are private invitation secrets; rooms are ephemeral, expire after one hour and are not persisted. This is a local development API, not production-ready: add TLS, rate limits, persistent accounts, distributed state, and Flutter integration before public deployment.

## v0.4 — Flutter online battle screen
Create/join private rooms, copy invitation codes, poll authoritative state, submit answers and pass, display both clocks and winner. Uses Dart HttpClient and no new packages. Run the server, then `flutter run --dart-define=GAME_API=https://YOUR_SERVER` after generating platform scaffolding. Default is Android emulator host http://10.0.2.2:8080; local cleartext testing may require debug-only Android network configuration and iOS ATS exceptions. For physical phones use a reachable HTTPS endpoint and Android INTERNET permission. No public endpoint is provisioned. Flutter SDK unavailable; mobile compilation and device tests remain outstanding. Polling is a development transport; persistent sessions and reconnect after app restart are not implemented.

## v0.5 — player progression backend
POST /profiles with {"name":"Player"} creates a profile and returns a bearer token. GET /me with that token returns profile and match history. GET /leaderboard returns the top 100. Supply profile bearer tokens when creating or joining rooms; use the returned room token for match actions. Registered private matches award 100 XP to winners and 25 to losers, once per match. Guest matches remain unranked. Results settle when a completed match is observed by a client. Set PROFILE_FILE to a writable persistent path. This is a single-process development store, not production authentication: no recovery, rate limiting, anti-farming, moderation or database migrations yet. Mobile profile UI and secure token storage are pending. Do not expose publicly as-is.

## v0.6
106 title puzzles shared between offline and online modes; catalogue structure tested, metadata not independently verified. Mobile profile registration, secure token storage, leaderboard and recent match scores added. Online room creation/join now sends profile identity, while subsequent match actions use the room token. Flutter SDK unavailable; mobile changes not compiled. No account recovery or deletion yet. Before public release add TLS, rate limits, durable database, account deletion/recovery, privacy policy and store billing. Private matches currently award XP and are vulnerable to collusion; do not launch ranked rewards as-is.

Server container (not built here): `docker build -t missing-beat ./server` then `docker run --rm -p 8080:8080 -v missing-beat-data:/data missing-beat`. Use HTTPS reverse proxy for production. Run `node --test server/*.test.mjs` from project root. For Flutter use `flutter create --platforms=android,ios .`, `flutter pub get`, `flutter test`, and `flutter run --dart-define=GAME_API=https://YOUR_HOST` after configuring secure storage platform requirements and network permissions. No live host has been provisioned.

## v0.7
Ranked matchmaking via POST /matchmaking (registered accounts only), private matches now unranked, daily five-question challenge via GET/POST /daily, mobile screens added. Nine Node tests passed. Queue and daily progress are in-memory; restart resets them. No public deployment or Flutter compilation performed. Ranked collusion and disconnect handling need further work. UTC daily reset. Catalogue unchanged (106 songs).

## v0.8
118 puzzles (new metadata not independently verified). Offline browser playtest in web/index.html, with original synthesized sound effects and responsive layout. Serve web/ with any static HTTP server. Native Flutter SDK is unavailable in this environment; native builds remain untested. Browser JavaScript syntax checked, browser interactive testing outstanding. Server tests: node --test server/*.test.mjs (9 passed). For native testing install Flutter, generate platform scaffolding with flutter create --platforms=ios,android . (back up existing files first), flutter pub get, flutter analyze, flutter test, flutter run. iOS requires macOS/Xcode and signing. Browser edition does not connect to multiplayer backend.

## v0.9
Daily challenge progress is saved in the existing profile JSON file and survives restart when a persistent volume is mounted. Added GET /health and a restart regression test. Active rooms and matchmaking queues remain ephemeral. Single-server storage only; no cloud database provisioned. GitHub Actions workflow in .github/workflows/check.yml generates native scaffolding and attempts Android debug and iOS simulator builds; it has not been run remotely. Bundle ID is provisional. Use HTTPS for public deployment; no production hosting or payment integration is configured.

## Party Room
Host a 4-letter room, show a QR code, and let up to 20 phones join over WebSockets at `/party`. Everyone answers the same question at the same time. New clients announce countdown support on create, join, and reconnect. After the host starts, or after Play Again, the server holds a 3-second countdown only when every seated player announced that support, so every phone can show 3, 2, 1 and the rules. If any seated player is still on a client that does not announce countdown support, the first question starts immediately, matching live 1.0.5 rooms. The first question timer starts only after a countdown when one runs, and answers are rejected until the question is dealt. Correct answers score by finish order: 100 / 95 / 90 / 85 / 80 / 75 / 70 / 65 / 60 / 55 / 50 / 45 / 40 / 35 / 30 / 25 / 20 / 15 / 11 / 10. Wrong answers and timeouts earn 0 and cost a life. The server owns the lobby, shared question deadline, lives, elimination, and results, and still speaks the original Party Room fields so live 1.0.2 / 1.0.3 / 1.0.4 / 1.0.5 clients keep working. See `server/HOSTING.md` for Render/Fly deploy steps and set the GitHub Actions variable `GAME_API` to the HTTPS origin before TestFlight.

## v1.0 release preparation
193 candidate puzzles; account deletion endpoint and mobile UI; release documents and draft icon in release/. See release/LAUNCH.md for outstanding blockers.
