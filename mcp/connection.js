import OBSWebSocket from 'obs-websocket-js/json';
import { readFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { protocol, ordinaryEvents, subscriptionBits } from './catalog.js';

async function settings() {
  const path = process.env.OBS_CONFIG_PATH || join(homedir(), 'Library/Application Support/TapeMyDesk/obs-studio/plugin_config/obs-websocket/config.json');
  const cfg = JSON.parse(await readFile(path, 'utf8'));
  if (!Number.isInteger(cfg.server_port) || cfg.server_port < 1 || cfg.server_port > 65535)
    throw new Error('Invalid server_port in OBS WebSocket settings.');
  return {url: 'ws://127.0.0.1:' + cfg.server_port, password: cfg.server_password};
}

function deadline(promise, ms, onTimeout) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => {
      reject(new Error('OBS timed out. Inspect current state before repeating a change.'));
      onTimeout();
    }, ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

export class Connection {
  #session;
  #connecting;
  #subscriptionQueue = Promise.resolve();
  #mask = ordinaryEvents.reduce((mask, group) => mask | subscriptionBits[group], 0);
  #events = [];
  #sequence = 0;

  async ready() {
    if (this.#session?.client.identified) return this.#session;
    if (!this.#connecting)
      this.#connecting = this.#connect().finally(() => { this.#connecting = undefined; });
    return this.#connecting;
  }

  async #connect() {
    const {url, password} = await settings();
    const client = new OBSWebSocket();
    const session = {client, closed: new AbortController()};
    const close = () => { void client.disconnect().catch(() => {}); };
    client.once('ConnectionClosed', error => {
      session.closed.abort(new Error('OBS disconnected. Check the app before repeating an operation. ' + error.message));
      if (this.#session === session) {
        this.#session = undefined;
        this.#append('ConnectionClosed', {code: error.code});
      }
    });
    for (const {eventType} of protocol.events)
      client.on(eventType, data => this.#append(eventType, data ?? {}));
    try {
      await deadline(client.connect(url, password, {rpcVersion: 1, eventSubscriptions: this.#mask}), 6000, close);
    } catch (err) {
      throw new Error('Cannot connect to local OBS. Use obs_launch, check WebSocket Server Settings, then retry. ' + err.message);
    }
    this.#session = session;
    this.#append('Connected', {});
    return session;
  }

  #append(type, data) {
    this.#events.push({cursor: ++this.#sequence, time: new Date().toISOString(), type, data});
    if (this.#events.length > 512) this.#events.shift();
  }

  async run(operation, timeoutMs = 30000) {
    const {client, closed} = await this.ready();
    const signal = closed.signal;
    signal.throwIfAborted();
    let onAbort;
    const disconnected = new Promise((_, reject) => {
      onAbort = () => reject(signal.reason);
      signal.addEventListener('abort', onAbort, {once: true});
    });
    try {
      return await deadline(Promise.race([operation(client), disconnected]), timeoutMs,
        () => { void client.disconnect().catch(() => {}); });
    } finally {
      signal.removeEventListener('abort', onAbort);
    }
  }

  call(type, data = {}) { return this.run(client => client.call(type, data)); }
  batch(requests, options, timeoutMs) { return this.run(client => client.callBatch(requests, options), timeoutMs); }

  subscribe(groups) {
    const update = this.#subscriptionQueue.then(async () => {
      const mask = groups.reduce((value, key) => value | subscriptionBits[key], 0);
      await this.run(client => client.reidentify({eventSubscriptions: mask}));
      this.#mask = mask;
      return {groups, cursor: this.#sequence};
    });
    this.#subscriptionQueue = update.catch(() => {});
    return update;
  }

  async events({after = 0, limit = 50, types}) {
    await this.ready();
    const oldest = this.#events[0]?.cursor ?? this.#sequence + 1;
    const events = this.#events.filter(event => event.cursor > after && (!types || types.includes(event.type))).slice(0, limit);
    return {events, nextCursor: events.length === limit ? events.at(-1).cursor : this.#sequence,
      latestCursor: this.#sequence, oldestCursor: oldest, missed: after < oldest - 1};
  }

  async close() { if (this.#session) await this.#session.client.disconnect(); }
}
