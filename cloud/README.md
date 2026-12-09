# Carrot Stride online beta

The Worker serves the Android download, friend race rooms, and the public leaderboard. Each room lasts seven days. Runners use balanced presets and bring their active Uma. Players can publish or remove their leaderboard entry from the app. Entries include a nickname, lifetime step total, and best Uma's name, level, and power. Rankings use player-reported totals. The offline daily races still run on the phone.

## Deploy from a free Cloudflare account

From `carrot-stride/cloud`, prepare the verified APK and create the database:

```sh
node --test worker.test.mjs
node prepare-apk.mjs ../../Carrot-Stride-0.3.0.apk
npx wrangler login
npx wrangler d1 create carrot-stride-races
```

Set its database ID in `wrangler.jsonc` and keep the binding named `RACES`. Apply the schema and publish:

```sh
npx wrangler d1 migrations apply RACES --remote
npx wrangler deploy
```

Open the HTTPS `workers.dev` address for the Android installer. In **Races → Race a friend**, both players use the same server address. The host creates a room and copies the code. Their friend enters it in **Join a room**. Both players see the names and Umas in the lobby. The host taps **Start race** when both players are ready. Each phone plays the animation using the server’s result. Older app versions can still use their original invite races.

The Worker and D1 remain available with the PC off, within Cloudflare's free-tier limits. Use the same Android signing identity for subsequent APK releases.
