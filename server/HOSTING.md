# Host the Missing Beat party server

The game API is a single Node process. It serves the existing HTTP routes and Party Room WebSockets on `/party`. Rooms live in memory, so run **one** always-on instance.

## Health check

`GET /health` returns `{"status":"ok","partyRooms":0}`.

## Render

1. Create a Render account and connect this repository.
2. New → Blueprint, and select `render.yaml`.
3. Wait for the Docker deploy. Copy the HTTPS origin, for example `https://missing-beat-api.onrender.com`.
4. Confirm `https://YOUR-HOST/health`.

Render terminates TLS and forwards WebSockets on the same host.

## Fly.io

```bash
fly auth login
fly launch --copy-config --no-deploy
fly volumes create missing_beat_data --size 1
fly deploy
```

Use the issued `https://missing-beat-api.fly.dev` origin.

## Wire the iPhone build

In GitHub: Settings → Secrets and variables → Actions → Variables.

- Name: `GAME_API`
- Value: the HTTPS origin only, with no trailing slash

The TestFlight workflow reads `vars.GAME_API` and passes `--dart-define=GAME_API=...`. You can also store the same origin as the `GAME_API` secret; the variable is enough because this URL is not a credential.

## Local check

```bash
node server/api.mjs
curl http://127.0.0.1:8080/health
flutter run --dart-define=GAME_API=http://127.0.0.1:8080
```
