# Liftwright

An open-source, self-hosted strength coach for ChatGPT and Claude that knows your training and your recovery.

**[Try the demo](https://okanakdemirr.github.io/liftwright/?demo)** with 13 weeks of sample data. There is nothing to install and no account to create.

<p>
  <img src="docs/images/home.png" width="24%" alt="Home: today's plan and the week">
  <img src="docs/images/workout.png" width="24%" alt="A workout with a suggested weight and the rest timer">
  <img src="docs/images/history.png" width="24%" alt="A finished workout with every set">
  <img src="docs/images/exercise.png" width="24%" alt="Progress of one exercise">
</p>

Train with the app on your phone, from a chat, or from your watch. Everything ends up in one history. Ask ChatGPT or Claude to plan your week, log a set or explain why the bench press has stalled. They read your real history and your notes about injuries and, if you connect a Garmin watch, your sleep, HRV and resting heart rate.

The app also works on its own: offline, without a server, with your data on your device.

<p>
  <img src="docs/images/chat.png" width="70%" alt="Claude advises against more weight on the bench press today, based on the last sets, sleep, HRV and resting heart rate">
</p>

## How it fits together

```mermaid
flowchart TB
  Chat["ChatGPT and Claude"] <-->|"MCP, OAuth"| Server
  App["Phone app<br>offline-first PWA"] <-->|"two-way sync"| Server["Your server<br>Node.js, SQLite"]
  Server -->|"rest, workout and meal reminders"| App
  Server -->|"plans"| Watch["Garmin watch app"]
  Watch -->|"recorded workout"| Garmin["Garmin Connect"]
  Garmin -->|"activities, sleep, heart rate"| Server
```

## The interesting parts

- **Offline-first sync.** The app reads and writes only local data and catches up later. When two devices changed the same workout, a three-way merge compares both with the last common version, set by set, so a set logged on the phone and one logged in a chat both survive. See [`syncFormat.js`](src/syncFormat.js).
- **Sign-in for assistants.** The server is its own OAuth 2.1 provider, with dynamic client registration and PKCE. Only ChatGPT, Claude and local clients can receive a sign-in code, and tokens are stored as hashes. See [`auth.js`](server/src/auth.js).
- **A workout card inside the chat.** The assistant shows an interactive card where you check off sets and watch the rest timer, in step with the phone. See [`widget/`](server/widget).
- **Encrypted health data.** Daily summaries are sealed with AES-256-GCM, with one key per person kept outside the database. Deleting a key makes old backups unreadable too. See [`vault.js`](server/src/health/vault.js).
- **Honest answers.** A missing measurement is "unknown", never zero, and a comparison with too little data says so. Advice about recovery needs two independent signs. See [`analysis.js`](server/src/health/analysis.js).
- **Garmin activity files, read by hand.** Garmin's API only sums sets up per exercise, so the server unpacks the original FIT file to find each set and the heart rate during it. See [`fit.js`](server/src/garmin/fit.js).
- **A watch app and a watch face.** The app, written in Monkey C, turns a plan into a workout for the watch's own strength activity. The result comes back into the history by itself. See [`watch/`](watch) and [`watchface/`](watchface).

## Features

- **Workouts:** plans that repeat on chosen weekdays, 81 built-in exercises plus your own, your last numbers next to every set, and a hint when it is time for more weight
- **Timers:** rest, countdown, intervals and stopwatch
- **Progress:** history, streaks, personal records, charts, muscle map and body weight
- **Your data:** stored on the device, with JSON export and import

With the server:

- **Sync** between devices
- **Notifications** when a rest ends, on the morning of a workout day, and for reminders such as meals
- **ChatGPT and Claude** can start workouts, log sets, edit and schedule plans, and read your history
- **Garmin watch (optional):** sleep, heart rate, HRV and recovery, and workouts recorded on the watch

To use the app without a server, [open it](https://okanakdemirr.github.io/liftwright/). On iPhone, open it in Safari and choose Share > Add to Home Screen.

## Development

The app needs Node.js 20.19 or newer.

```bash
npm install
npm run dev       # dev server with hot reload
npm run build     # production build in dist/
```

Pull requests run the tests. Pushing to `main` runs them again and, when they pass, publishes the app to GitHub Pages. A version tag publishes the server's Docker image. To run your own changes in Docker, `docker build -t liftwright .` and start with `IMAGE=liftwright docker compose up -d`.

## Server (optional)

You need [Docker](https://docs.docker.com/get-docker/) and an HTTPS address that ChatGPT, Claude and your phone can reach.

```bash
mkdir -p liftwright/data && cd liftwright
curl -fLO https://github.com/okanakdemirr/liftwright/releases/latest/download/compose.yaml
curl -fL -o settings.conf https://github.com/okanakdemirr/liftwright/releases/latest/download/settings.conf.example
# now set PUBLIC_URL and TIMEZONE in settings.conf
docker compose up -d --wait
docker compose exec coach coach add-user <username>    # prints the password once
```

If the server does not start, `docker compose logs` says why; an empty `PUBLIC_URL` is the usual reason.

The server listens on `127.0.0.1:8095`, so point your HTTPS proxy or tunnel there. With [Tailscale](https://tailscale.com/kb/1223/funnel), `tailscale funnel --bg 8095` does it and prints the address for `PUBLIC_URL`. After changing a setting, run `docker compose up -d --wait` again. Every setting is explained in [`settings.conf.example`](settings.conf.example).

- **App:** open [the app](https://okanakdemirr.github.io/liftwright/), then sign in under Settings with your server's address.
- **ChatGPT or Claude:** add `https://your-server.example/mcp` as a custom connector and sign in.
- **New password:** `docker compose exec coach coach reset-link` prints a link that works once, for 15 minutes.
- **Update:** `docker compose pull && docker compose up -d --wait`. Everything worth keeping is in `data/`: the database, the keys and 30 daily backups. Keep a copy of that folder somewhere else too.

<details>
<summary>Without Docker</summary>

With Node.js 24 or newer:

```bash
git clone https://github.com/okanakdemirr/liftwright.git
cd liftwright
cp settings.conf.example settings.conf    # then set PUBLIC_URL and TIMEZONE in it
cd server
npm ci
npm run build                             # the workout card shown in chat
mkdir -p data
node --env-file=../settings.conf src/cli.js add-user <username>
node --env-file=../settings.conf src/index.js
```

</details>

To connect a Garmin watch, sign in to the app and open Settings > Watch. You need a personal API key from Garmin Connect. It is meant for your own data only, so everyone should run their own server. Liftwright only reads from Garmin. The optional watch app in `watch/` opens your plans in the watch's own strength activity; put your server's address in it (see `watch/Address.mc.example`), build it with the Connect IQ SDK and link it in the same settings. The watch face in `watchface/` shows your next workout and weekly goal next to the time, heart rate, steps and calories. Health data is encrypted with keys in `data/health-keys`, which are not part of the database: copying the database alone does not copy readable health data.

`server/deploy.sh` and `server/reset-password.sh` are the scripts for my own machine; `server/fitcoach.service` is an example systemd unit.

## Tech stack

- **App:** vanilla JavaScript, Vite, Workbox, LocalStorage
- **Server:** Node.js, Express, SQLite, MCP SDK, Web Push
- **Watch:** Monkey C, Connect IQ

See [CLAUDE.md](CLAUDE.md) for the project structure, architecture and code conventions.

## License

[MIT](LICENSE)
