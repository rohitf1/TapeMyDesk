// Run explicitly on macOS with OBS open. Pass one or more UUIDs for the monitors to record.
// Requires ffprobe and ffmpeg. The test creates and removes one recording per selected monitor.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {copyFile, mkdtemp, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';
import {fileURLToPath} from 'node:url';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';

const displays = process.argv.slice(2);
assert(displays.length, 'Pass a display UUID from obs_monitor_controls status.');
const client = new Client({name:'monitor-pause-test', version:'1'});
await client.connect(new StdioClientTransport({
  env: process.env.OBS_CONFIG_PATH ? {OBS_CONFIG_PATH: process.env.OBS_CONFIG_PATH} : {},
  command:process.execPath, args:[fileURLToPath(new URL('../server.js', import.meta.url))]
}));

async function control(action, displayUuid = displays[0]) {
  const args = action === 'start' && displays.length > 1
    ? {action:'startTogether', displayUuids:displays} : {action, displayUuid};
  const reply = await client.callTool({name:'obs_monitor_controls', arguments:args});
  assert(!reply.isError, reply.content[0]?.text);
  return reply.structuredContent;
}

function readPackets(path) {
  const output = execFileSync('ffprobe', ['-v', 'error', '-show_packets', '-show_data_hash', 'sha256',
    '-show_entries', 'packet=stream_index,pts_time,duration_time,data_hash', '-of', 'json', path]);
  const packets = JSON.parse(output).packets;
  return [0, 1].map(index => packets.filter(packet => packet.stream_index === index));
}

const temp = await mkdtemp(join(tmpdir(), 'obs-pause-test-'));
let files;
try {
  assert.equal((await control('status')).state, 'idle');
  const start = await control('start');
  files = start.lastFiles;
  assert.deepEqual(new Set(Object.keys(files)), new Set(displays));
  const previous = new Map(displays.map(id => [id, [[], []]]));
  const intervals = [650, 2450, 510, 480];
  for (const [cycle, interval] of intervals.entries()) {
    const member = displays[cycle % displays.length];
    if (cycle) assert.equal((await control('resume', member)).state, 'recording');
    await delay(interval);
    const saved = await control('pause', member);
    assert.equal(saved.state, 'paused');
    assert.deepEqual(saved.lastFiles, files);
    const durations = [];
    for (const id of displays) {
      const snapshot = join(temp, 'paused.mp4');
      await copyFile(files[id], snapshot);
      const tracks = readPackets(snapshot);
      const ends = tracks.map((track, index) => {
        const earlier = previous.get(id)[index];
        assert(track.length > earlier.length);
        for (let i = 1; i < track.length; i++)
          assert(Number(track[i].pts_time) > Number(track[i - 1].pts_time));
        assert.deepEqual(track.slice(0, earlier.length).map(p => p.data_hash), earlier.map(p => p.data_hash));
        return Number(track.at(-1).pts_time) + Number(track.at(-1).duration_time);
      });
      assert(Math.abs(ends[0] - ends[1]) < 0.065, 'Audio and video diverged');
      execFileSync('ffmpeg', ['-nostdin', '-v', 'error', '-xerror', '-i', snapshot, '-f', 'null', '-']);
      previous.set(id, tracks);
      durations.push(ends[0]);
    }
    assert(Math.max(...durations) - Math.min(...durations) < 0.04, 'Monitor timelines diverged');
  }
  await control('stop', displays.at(-1));
  for (let i = 0; i < 100 && (await control('status')).state === 'stopping'; i++) await delay(100);
  assert.equal((await control('status')).state, 'idle');
  for (const id of displays)
    assert.deepEqual(readPackets(files[id]).map(track => track.map(p => p.data_hash)),
      previous.get(id).map(track => track.map(p => p.data_hash)));
} finally {
  try {
    let status = await control('status');
    if (files && Object.keys(files).every(id => status.lastFiles[id] === files[id])) {
      if (['paused', 'recording'].includes(status.state)) await control('stop');
      for (let i = 0; i < 100 && (status = await control('status')).state === 'stopping'; i++) await delay(100);
      if (status.state === 'idle') for (const file of Object.values(files)) await rm(file, {force:true});
    }
  } finally {
    await client.close();
    await rm(temp, {recursive:true, force:true});
  }
}
