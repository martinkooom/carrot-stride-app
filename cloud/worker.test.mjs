import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createWorker} from './worker-core.mjs';

const bytes = Buffer.from([0, 1, 2, 80, 75, 255]);
const info = {name: 'test.apk', size: bytes.length, parts: ['/one', '/two']};
const worker = createWorker(info);

function fixture() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('./migrations/0001_invite_races.sql', import.meta.url), 'utf8'));
  db.exec(readFileSync(new URL('./migrations/0002_race_apples.sql', import.meta.url), 'utf8'));
  db.exec(readFileSync(new URL('./migrations/0003_leaderboard.sql', import.meta.url), 'utf8'));
  db.exec(readFileSync(new URL('./migrations/0004_race_distances_and_uma_stats.sql', import.meta.url), 'utf8'));
  db.exec(readFileSync(new URL('./migrations/0005_friend_race_rooms.sql', import.meta.url), 'utf8'));
  const RACES = {
    prepare(sql) {
      return {
        all: async () => ({results: db.prepare(sql).all()}),
        bind(...args) {
          return {first: async () => db.prepare(sql).get(...args), run: async () => db.prepare(sql).run(...args)};
        },
      };
    },
  };
  const ASSETS = {fetch: async req => new Response(new URL(req.url).pathname === '/one' ? bytes.subarray(0, 3) : bytes.subarray(3))};
  return {db, env: {RACES, ASSETS}};
}

const code = 'ABCDEF2345';
const host = '0'.repeat(64), guest = '1'.repeat(64), stranger = '2'.repeat(64);
async function submit(env, action, token, body, route = 'races') {
  const response = await worker.fetch(new Request('https://stride.example/api/' + route + '/' + action, {
    method: 'POST', headers: {'authorization': 'Bearer ' + token, 'content-type': 'application/json'},
    body: JSON.stringify(body),
  }), env);
  return {status: response.status, body: await response.json()};
}
const player = {code, name: 'Haru Urara', style: 'steady'};

const roomHost = {...player, nickname: 'Walker', umaId: 'haru-urara'};
const roomGuest = {...player, nickname: 'Sprinter', name: 'Tokai Teio', umaId: 'tokai-teio'};
const room = (env, action, token, input = {code}) => submit(env, action, token, input, 'rooms');

test('room reveals both profiles and waits for the host to start once', async () => {
  const {env} = fixture();
  assert.equal((await room(env, 'create', host, player)).status, 400);
  assert.equal((await room(env, 'create', host, roomHost)).status, 200);
  assert.equal((await room(env, 'start', host)).status, 409);
  assert.equal((await submit(env, 'join', guest, player)).status, 404);
  const joined = await room(env, 'join', guest, roomGuest);
  assert.equal(joined.status, 200);
  assert.equal(joined.body.host.nickname, 'Walker');
  assert.equal(joined.body.guest.nickname, 'Sprinter');
  assert.equal(joined.body.guest.name, 'Tokai Teio');
  assert.equal(joined.body.guest.umaId, 'tokai-teio');
  assert.equal(joined.body.host.milliseconds, null);
  assert.equal(joined.body.guest.milliseconds, null);
  assert.equal(joined.body.winner, null);
  assert.equal((await room(env, 'status', stranger)).status, 403);
  assert.equal((await room(env, 'join', stranger, roomGuest)).status, 409);
  assert.equal((await room(env, 'start', guest)).status, 403);
  const [first, retry] = await Promise.all([room(env, 'start', host), room(env, 'start', host)]);
  assert.equal(first.status, 200);
  assert.ok(first.body.winner);
  assert.ok(first.body.host.milliseconds > 0);
  assert.deepEqual(first, retry);
  assert.deepEqual((await room(env, 'status', guest)).body, {...first.body, role: 'guest'});
  assert.equal((await room(env, 'leave', guest)).body.cancelled, false);
});

test('leaving before the start closes the room for both players', async () => {
  const {env} = fixture();
  await room(env, 'create', host, roomHost);
  await room(env, 'join', guest, roomGuest);
  assert.equal((await room(env, 'leave', stranger)).status, 403);
  const left = await room(env, 'leave', guest);
  assert.equal(left.status, 200);
  assert.equal(left.body.cancelled, true);
  assert.equal((await room(env, 'status', host)).body.cancelled, true);
  assert.equal((await room(env, 'start', host)).body.winner, null);
  assert.deepEqual(await room(env, 'leave', guest), left);
});

test('host and friend can retrieve the same persisted race; retries do not reroll', async () => {
  const {env} = fixture();
  const created = await submit(env, 'create', host, {...player, apple: true});
  assert.equal(created.status, 200);
  assert.equal(created.body.meters, 1600);
  assert.equal(created.body.guest, null);
  const joined = await submit(env, 'join', guest, {...player, name: 'Gold Ship', style: 'front'});
  assert.equal(joined.status, 200);
  assert.equal(joined.body.guest.name, 'Gold Ship');
  assert.equal(joined.body.host.apple, true);
  assert.equal(joined.body.guest.apple, false);
  assert.ok(joined.body.host.milliseconds > 0);
  const finished = await submit(env, 'status', host, {code});
  assert.equal(finished.body.winner, joined.body.winner);
  assert.deepEqual((await submit(env, 'join', guest, {...player, name: 'Tokai Teio'})).body, joined.body);
});

test('invite creation validates distance and both runners use the host distance', async () => {
  const {env} = fixture();
  assert.equal((await submit(env, 'create', host, {...player, meters: 1800})).status, 400);
  const created = await submit(env, 'create', host, {...player, meters: 2800});
  assert.equal(created.body.meters, 2800);
  const joined = await submit(env, 'join', guest, {...player, meters: 1200});
  assert.equal(joined.body.meters, 2800);
  assert.ok(joined.body.host.milliseconds > 160000);
  assert.ok(joined.body.guest.milliseconds > 160000);
});

test('one slot, invite privacy and expiry', async () => {
  const {db, env} = fixture();
  assert.equal((await submit(env, 'create', host, player)).status, 200);
  assert.equal((await submit(env, 'status', stranger, {code})).status, 403);
  const results = await Promise.all([submit(env, 'join', guest, player), submit(env, 'join', stranger, player)]);
  assert.deepEqual(results.map(r => r.status).sort(), [200, 409]);
  db.exec('UPDATE invite_races SET expires=0');
  assert.equal((await submit(env, 'status', host, {code})).status, 404);
  await worker.scheduled(null, env);
  assert.equal(db.prepare('SELECT COUNT(*) AS count FROM invite_races').get().count, 0);
});

test('download responds with the exact bytes in order', async () => {
  const {env} = fixture();
  const url = 'https://stride.example/download/test.apk';
  const head = await worker.fetch(new Request(url, {method: 'HEAD'}), env);
  assert.equal(Number(head.headers.get('content-length')), bytes.length);
  const response = await worker.fetch(new Request(url), env);
  assert.equal(response.status, 200);
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), bytes);
});

test('leaderboard sorts both categories and a player can update or remove their own score', async () => {
  const {env} = fixture();
  const entry = {nickname: 'Walker', lifetime_steps: 25000, uma_name: 'Haru Urara', uma_level: 12, uma_power: 450};
  async function send(method, token, data, sort = 'steps') {
    const response = await worker.fetch(new Request('https://stride.example/api/leaderboard?sort=' + sort, {
      method,
      headers: {'authorization': 'Bearer ' + token, 'content-type': 'application/json'},
      body: data ? JSON.stringify(data) : undefined,
    }), env);
    return {status: response.status, data: await response.json()};
  }
  assert.equal((await send('PUT', '', entry)).status, 401);
  assert.equal((await send('PUT', host, {...entry, uma_power: 5001})).status, 400);
  assert.equal((await send('PUT', host, entry)).status, 200);
  assert.equal((await send('PUT', guest, {...entry, nickname: 'Runner', lifetime_steps: 10000, uma_power: 650})).status, 200);
  assert.equal((await send('PUT', host, {...entry, lifetime_steps: 26000})).status, 200);
  const steps = (await send('GET', '')).data.entries;
  assert.deepEqual(steps.map(row => row.nickname), ['Walker', 'Runner']);
  assert.deepEqual(Object.keys(steps[0]).sort(), Object.keys(entry).sort());
  assert.equal(steps[0].lifetime_steps, 26000);
  assert.deepEqual((await send('GET', '', null, 'power')).data.entries.map(row => row.nickname), ['Runner', 'Walker']);
  const uma_stats = {spd: 100, sta: 90, pwr: 80, guts: 70, wit: 110};
  assert.equal((await send('PUT', host, {...entry, uma_stats: {...uma_stats, wit: 111}})).status, 400);
  assert.equal((await send('PUT', host, {...entry, uma_stats})).status, 200);
  assert.deepEqual((await send('GET', '')).data.entries[0].uma_stats, uma_stats);
  assert.equal((await send('DELETE', stranger)).status, 200);
  assert.equal((await send('GET', '')).data.entries.length, 2);
  assert.equal((await send('DELETE', host)).status, 200);
  assert.deepEqual((await send('GET', '')).data.entries.map(row => row.nickname), ['Runner']);
});
