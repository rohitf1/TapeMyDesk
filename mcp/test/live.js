// Run explicitly against the installed server. Changes are scoped to a new temporary scene.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';
import {toolName} from '../catalog.js';

const c = new Client({name:'obs-live-verification',version:'1'});
await c.connect(new StdioClientTransport({
  env: process.env.OBS_CONFIG_PATH ? {OBS_CONFIG_PATH: process.env.OBS_CONFIG_PATH} : {},
  command:process.execPath,args:[process.argv[2] || 'server.js']}));
const call = async (name,args={}) => {
  const r = await c.callTool({name,arguments:args});
  assert(!r.isError, r.content[0]?.text);
  return r;
};
const sceneName = 'MCP test ' + randomUUID();
let sceneUuid;
try {
  const {availableRequests} = (await call('obs_get_version')).structuredContent;
  const tools = new Set((await c.listTools()).tools.map(t => t.name));
  for (const name of availableRequests) assert(tools.has(toolName(name)),name);
  const original = (await call('obs_get_current_program_scene')).structuredContent.currentProgramSceneUuid;
  const {cursor} = (await call('obs_subscribe_events',{groups:['Scenes','Inputs','SceneItems']})).structuredContent;
  sceneUuid = (await call('obs_create_scene',{sceneName})).structuredContent.sceneUuid;
  const {inputUuid,sceneItemId} = (await call('obs_create_input',{sceneUuid,inputName:sceneName + ' color',
    inputKind:'color_source_v3',inputSettings:{color:0xff22aa77,width:320,height:180},sceneItemEnabled:true})).structuredContent;
  const props = (await call('obs_source_properties',{sourceUuid:inputUuid})).structuredContent.properties;
  assert(props.some(p => p.name === 'color'));
  await call('obs_set_scene_item_transform',{sceneUuid,sceneItemId,sceneItemTransform:{positionX:17,positionY:13}});
  const item = (await call('obs_get_scene_item_transform',{sceneUuid,sceneItemId})).structuredContent;
  assert.equal(item.sceneItemTransform.positionX,17);
  await call('obs_set_source_private_settings',{sourceUuid:inputUuid,sourceSettings:{mcpTest:42}});
  assert.equal((await call('obs_get_source_private_settings',{sourceUuid:inputUuid})).structuredContent.sourceSettings.mcpTest,42);
  const shot = (await call('obs_preview',{sourceUuid:inputUuid,width:160})).content[0];
  assert.equal(shot.type,'image');
  assert.equal(Buffer.from(shot.data,'base64').readUInt16BE(),0xffd8);
  const batch = await call('obs_batch',{requests:[{requestType:'GetSceneItemEnabled',requestData:{sceneUuid,sceneItemId}},
    {requestType:'Sleep',requestData:{sleepMillis:10}}]});
  assert.equal(batch.structuredContent.executed,2);
  const events = (await call('obs_read_events',{after:cursor})).structuredContent.events;
  assert(events.some(e=>e.type==='SceneCreated' && e.data.sceneUuid===sceneUuid));
  const actions = (await call('obs_list_menu_actions',{query:'Settings'})).structuredContent.actions;
  assert(actions.length);
  assert((await call('obs_encoder_types')).structuredContent.encoders.length);
  assert((await call('obs_status')).structuredContent.GetStats.activeFps > 0);
  await call('obs_remove_scene',{sceneUuid});
  sceneUuid = undefined;
  assert.equal((await call('obs_get_current_program_scene')).structuredContent.currentProgramSceneUuid,original);
  assert(!(await call('obs_get_scene_list')).structuredContent.scenes.some(s=>s.sceneName===sceneName));
  console.log('Verified',tools.size,'MCP tools and',availableRequests.length,'live requests. Scene, source, transform, settings, JPEG, events, batch, menu and encoder checks passed. Temporary scene removed.');
} finally {
  try { if (sceneUuid) await call('obs_remove_scene',{sceneUuid}); }
  finally { await c.close(); }
}
