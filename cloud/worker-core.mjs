const lifetimeSeconds = 7 * 86400;
const invitePattern = /^[A-HJ-NP-Z2-9]{10}$/;
const raceDistances = new Set([1200, 1600, 2200, 2800]);
const styles = new Map([
  ['front', [70, 54, 56]],
  ['steady', [60, 60, 60]],
  ['closer', [54, 56, 70]],
]);

const json = (data, status = 200) =>
  Response.json(data, {status, headers: {'cache-control': 'no-store'}});
const error = (message, status) => json({error: message}, status);
const now = () => Math.floor(Date.now() / 1000);

async function bearerHash(request) {
  const match = /^Bearer ([a-f0-9]{64})$/.exec(request.headers.get('authorization') ?? '');
  if (!match) return null;
  const bytes = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(match[1]));
  return Array.from(new Uint8Array(bytes), x => x.toString(16).padStart(2, '0')).join('');
}

async function body(request) {
  if (!request.headers.get('content-type')?.startsWith('application/json') || !request.body) return null;
  const reader = request.body.getReader();
  const decoder = new TextDecoder();
  let total = 0, text = '';
  try {
    while (true) {
      const {value, done} = await reader.read();
      if (done) return JSON.parse(text + decoder.decode());
      total += value.byteLength;
      if (total > 1024) { await reader.cancel(); return null; }
      text += decoder.decode(value, {stream: true});
    }
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

function time(style, apple, meters) {
  const draws = crypto.getRandomValues(new Uint16Array(3));
  return Math.round(styles.get(style).reduce((sum, pace, i) => {
    const speed = 10 + Math.sqrt(pace * (apple ? 1.10 : 1)) * 0.62;
    return sum + (meters / 3) / (speed * (0.95 + draws[i] / 655350));
  }, 0) * 1000);
}

function state(row, role) {
  return json({
    role,
    code: row.code,
    expires: row.expires,
    meters: row.meters,
    host: {name: row.host_name, style: row.host_style, milliseconds: row.host_time, apple: row.host_apple === 1},
    guest: row.guest_token
      ? {name: row.guest_name, style: row.guest_style, milliseconds: row.guest_time, apple: row.guest_apple === 1}
      : null,
    winner: !row.guest_token ? null
      : row.host_time === row.guest_time ? 'tie' : row.host_time < row.guest_time ? 'host' : 'guest',
  });
}

async function onlineRace(request, db, action) {
  const token = await bearerHash(request);
  if (!token) return error('Race access token required.', 401);
  const input = await body(request);
  if (!input || typeof input.code !== 'string' || !invitePattern.test(input.code)) {
    return error('Enter a valid 10-character race code.', 400);
  }
  const {code, name, style} = input;
  const apple = input.apple === true ? 1 : 0;
  const timestamp = now();
  const select = () => db.prepare('SELECT * FROM invite_races WHERE code = ? AND expires > ?').bind(code, timestamp).first();
  if (action !== 'status' &&
      (typeof name !== 'string' || !/^[\p{L}\p{M}0-9 .'-]{1,32}$/u.test(name) ||
       !name.trim() || !styles.has(style))) {
    return error('Choose a runner and a race style.', 400);
  }

  if (action === 'create') {
    const meters = input.meters === undefined ? 1600 : input.meters;
    if (!raceDistances.has(meters)) return error('Choose a supported race distance.', 400);
    await db.prepare('INSERT OR IGNORE INTO invite_races (code, host_token, host_name, host_style, expires, host_apple, meters) VALUES (?,?,?,?,?,?,?)')
      .bind(code, token, name.trim(), style, timestamp + lifetimeSeconds, apple, meters).run();
    const row = await select();
    return row?.host_token === token
      ? state(row, 'host') : error('This code is taken. Create a new code.', 409);
  }

  const race = await select();
  if (!race) return error('Race code not found or expired.', 404);
  if (race.host_token === token) return state(race, 'host');
  if (race.guest_token === token) return state(race, 'guest');
  if (action === 'status') return error('This device is not entered in the race.', 403);
  if (race.guest_token) return error('This race already has two players.', 409);

  const joined = await db.prepare(
    'UPDATE invite_races SET guest_token=?, guest_name=?, guest_style=?, guest_apple=?, host_time=?, guest_time=? WHERE code=? AND expires>? AND guest_token IS NULL RETURNING *',
  ).bind(token, name.trim(), style, apple, time(race.host_style, race.host_apple === 1, race.meters), time(style, apple === 1, race.meters), code, timestamp).first();
  if (joined) return state(joined, 'guest');
  const current = await select();
  return current?.guest_token === token
    ? state(current, 'guest') : error('This race already has two players.', 409);
}

const leaderboardName = value =>
  typeof value === 'string' && /^[\p{L}\p{M}0-9 .’'-]{1,32}$/u.test(value) && value.trim();
const boundedInteger = (value, min, max) => Number.isSafeInteger(value) && value >= min && value <= max;
const statKeys = ['spd', 'sta', 'pwr', 'guts', 'wit'];

async function leaderboard(request, db) {
  if (request.method === 'GET') {
    const sort = new URL(request.url).searchParams.get('sort');
    const columns = 'nickname, lifetime_steps, uma_name, uma_level, uma_power, uma_stats';
    const statements = sort === 'power'
      ? 'uma_power DESC, updated_at, player_key'
      : 'lifetime_steps DESC, updated_at, player_key';
    const {results} = await db.prepare(`SELECT ${columns} FROM leaderboard ORDER BY ${statements} LIMIT 50`).all();
    return json({entries: results.map(({uma_stats, ...row}) =>
      uma_stats == null ? row : {...row, uma_stats: JSON.parse(uma_stats)})});
  }
  if (!['PUT', 'DELETE'].includes(request.method)) return error('Method not allowed.', 405);
  const token = await bearerHash(request);
  if (!token) return error('Leaderboard access token required.', 401);
  if (request.method === 'DELETE') {
    await db.prepare('DELETE FROM leaderboard WHERE player_key = ?').bind(token).run();
    return json({ok: true});
  }
  const entry = await body(request);
  if (!entry || !leaderboardName(entry.nickname) || !leaderboardName(entry.uma_name) ||
      !boundedInteger(entry.lifetime_steps, 0, 2000000000) ||
      !boundedInteger(entry.uma_level, 1, 10000000) ||
      !boundedInteger(entry.uma_power, 0, 5000)) {
    return error('Use a nickname of up to 32 letters, numbers, spaces, or name punctuation.', 400);
  }
  let stats = null;
  if (entry.uma_stats !== undefined) {
    const values = entry.uma_stats;
    if (!values || statKeys.some(key => !boundedInteger(values[key], 0, 1000)) ||
        statKeys.reduce((sum, key) => sum + values[key], 0) !== entry.uma_power) {
      return error('Uma stats must match the published power.', 400);
    }
    stats = JSON.stringify(Object.fromEntries(statKeys.map(key => [key, values[key]])));
  }
  await db.prepare(`
    INSERT INTO leaderboard (player_key, nickname, lifetime_steps, uma_name, uma_level, uma_power, uma_stats, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(player_key) DO UPDATE SET nickname=excluded.nickname,
      lifetime_steps=excluded.lifetime_steps, uma_name=excluded.uma_name,
      uma_level=excluded.uma_level, uma_power=excluded.uma_power, uma_stats=excluded.uma_stats,
      updated_at=excluded.updated_at
  `).bind(token, entry.nickname.trim(), entry.lifetime_steps, entry.uma_name.trim(),
    entry.uma_level, entry.uma_power, stats, now()).run();
  return json({ok: true});
}

async function download(request, assets, apk) {
  const headers = {
    'content-type': 'application/vnd.android.package-archive',
    'content-disposition': 'attachment; filename="' + apk.name + '"',
    'content-length': String(apk.size),
    'cache-control': 'public, max-age=3600',
  };
  if (request.method === 'HEAD') return new Response(null, {headers});
  const first = await assets.fetch(new Request(new URL(apk.parts[0], request.url)));
  if (!first.ok || !first.body) return error('The APK is unavailable.', 503);
  let reader = first.body.getReader();
  let index = 1;
  const stream = new ReadableStream({
    async pull(controller) {
      while (true) {
        const {value, done} = await reader.read();
        if (!done) { controller.enqueue(value); return; }
        reader.releaseLock();
        if (index >= apk.parts.length) { controller.close(); return; }
        const next = await assets.fetch(new Request(new URL(apk.parts[index++], request.url)));
        if (!next.ok || !next.body) { controller.error(new Error('APK part unavailable')); return; }
        reader = next.body.getReader();
      }
    },
    cancel(reason) { return reader.cancel(reason).catch(() => {}); },
  });
  return new Response(stream, {headers});
}

export function createWorker(releases) {
  const apks = new Map((Array.isArray(releases) ? releases : [releases])
    .map(apk => ['/download/' + apk.name, apk]));
  return {
    async fetch(request, env) {
      const {pathname} = new URL(request.url);
      const action = /^\/api\/races\/(create|join|status)$/.exec(pathname);
      try {
        if (action && request.method === 'POST') return await onlineRace(request, env.RACES, action[1]);
        if (pathname === '/api/leaderboard') return await leaderboard(request, env.RACES);
        const apk = apks.get(pathname);
        if (apk && ['HEAD', 'GET'].includes(request.method)) {
          return await download(request, env.ASSETS, apk);
        }
        return error('Route not found.', 404);
      } catch {
        return error('The server could not complete this request. Try again shortly.', 503);
      }
    },
    async scheduled(_, env) {
      await env.RACES.prepare('DELETE FROM invite_races WHERE expires <= ?').bind(now()).run();
    },
  };
}
