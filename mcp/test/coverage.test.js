import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';
import {requests, toolName} from '../catalog.js';

test('every request in the pinned OBS dispatcher has an individually discoverable MCP tool', async t => {
  const dispatcher = await readFile(new URL('../../obs-studio/plugins/obs-websocket/src/requesthandler/RequestHandler.cpp', import.meta.url),'utf8');
  const names = Array.from(dispatcher.matchAll(/\{"(\w+)",\s*&RequestHandler::/g), m => m[1]);
  assert.deepEqual(new Set(names), new Set(requests.keys()));
  const client = new Client({name:'coverage',version:'1'});
  await client.connect(new StdioClientTransport({command:process.execPath,args:[fileURLToPath(new URL('../server.js',import.meta.url))]}));
  t.after(() => client.close());
  const tools = (await client.listTools()).tools;
  const actual = new Set(tools.map(tool => tool.name));
  assert.equal(actual.size, tools.length);
  const monitor = tools.find(tool => tool.name === 'obs_monitor_controls').inputSchema.properties;
  assert.equal(monitor.quality, undefined);
  assert.equal(monitor.resolution, undefined);
  assert(monitor.action.enum.includes('reviewCleanup'));
  assert(monitor.action.enum.includes('revealLatest'));
  assert(monitor.action.enum.includes('enableHiDPI'));
  assert(monitor.action.enum.includes('startTogether'));
  assert.equal(monitor.displayUuids.uniqueItems, true);
  assert.equal(monitor.displayUuids.minItems, 2);
  for (const input of [{action:'startTogether'}, {action:'startTogether', displayUuids:['x', 'x']},
                       {action:'start', displayUuids:['x','y']}]) {
    const rejected = await client.callTool({name:'obs_monitor_controls', arguments:input});
    assert.equal(rejected.isError, true);
  }
  assert.deepEqual(monitor.scope.enum, ['today', 'exceptToday', 'all']);
  for (const name of names) assert(actual.has(toolName(name)), name);
  const invalid = await client.callTool({name:'obs_create_scene',arguments:{}});
  assert.equal(invalid.isError,true);
  const event = await client.callTool({name:'obs_search',arguments:{query:'InputVolumeMeters'}});
  assert.equal(event.structuredContent.eventType,'InputVolumeMeters');
  const inventory = await client.readResource({uri:'obs://catalog/inventory'});
  assert(inventory.contents[0].text.includes('CreateCanvas') || inventory.contents[0].text.includes('program canvases'));
});
