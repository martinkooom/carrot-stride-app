# Carrot Stride online beta

The Worker serves the Android download and invite-code races. Each invite lasts seven days. The two players use balanced presets and their active Uma names. Local saves and step data stay on each device. The offline daily races still run on the phone.

## Deploy from a free Cloudflare account

From the `cloud` directory, prepare the verified APK and create the database:

```sh
node --test worker.test.mjs
node prepare-apk.mjs /path/to/Carrot-Stride-0.4.1.apk
npx wrangler login
npx wrangler d1 create carrot-stride-races
```

Set its database ID in `wrangler.jsonc` and keep the binding named `RACES`. Apply the schema and publish:

```sh
npx wrangler d1 migrations apply RACES --remote
npx wrangler deploy
```

Open the HTTPS `workers.dev` address for the Android installer. In **Races → Race a friend**, both players enter that same server address. The host copies an invite code, and the friend pastes it into **Join race**. The host taps **Refresh result** to see how the race finished.

The Worker and D1 remain available with the PC off, within Cloudflare's free-tier limits. Use the same Android signing identity for subsequent APK releases.
