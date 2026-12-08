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
  const RACES = {
    prepare(sql) {
      return {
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
async function submit(env, action, token, body) {
  const response = await worker.fetch(new Request('https://stride.example/api/races/' + action, {
    method: 'POST', headers: {'authorization': 'Bearer ' + token, 'content-type': 'application/json'},
    body: JSON.stringify(body),
  }), env);
  return {status: response.status, body: await response.json()};
}
const player = {code, name: 'Haru Urara', style: 'steady'};

test('host and friend can retrieve the same persisted race; retries do not reroll', async () => {
  const {env} = fixture();
  const created = await submit(env, 'create', host, {...player, apple: true});
  assert.equal(created.status, 200);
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
