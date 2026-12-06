import { Server } from '@modelcontextprotocol/sdk/server/index.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { ListToolsRequestSchema, CallToolRequestSchema, ListResourcesRequestSchema, ReadResourceRequestSchema } from '@modelcontextprotocol/sdk/types.js';
import Ajv from 'ajv';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { object, textField, intField, requests, protocol, requestSchema, subscriptionBits, toolName } from './catalog.js';
import { Connection } from './connection.js';

const obs = new Connection();
const ajv = new Ajv({strict: false, ownProperties: true});
const tools = new Map();
const server = new Server({name: 'tapemydesk', version: '1.0.0'}, {
  capabilities: {tools: {}, resources: {}},
  instructions: 'Use obs_status for orientation, obs_preview for a visual check, and obs_search to find exact requests, arguments and events. Use explicit start/stop and set operations for repeatable workflows. Inspect status after a timeout. Use native property discovery for device and filter settings. Scene items use IDs scoped to their scene. The native tools require the custom OBS build.'
});

const result = data => ({content: [{type: 'text', text: JSON.stringify(data)}], structuredContent: data});
function register(name, description, inputSchema, readOnly, run) {
  if (tools.has(name)) throw new Error('Duplicate tool: ' + name);
  const annotations = {readOnlyHint: readOnly, destructiveHint: !readOnly, openWorldHint: !readOnly};
  tools.set(name, {definition: {name, description, inputSchema, annotations}, validate: ajv.compile(inputSchema), run});
}
function imageResult(data) {
  const match = /^data:(image\/[\w.+-]+);base64,([A-Za-z0-9+/=\s]+)$/.exec(data.imageData);
  if (!match) throw new Error('OBS returned an unsupported image payload.');
  return {content: [{type: 'image', mimeType: match[1], data: match[2]}]};
}

const modes = {serial: 0, frame: 1, parallel: 2};
const anyObject = {type: 'object', additionalProperties: true};
const vars = {type: 'object', additionalProperties: {type: 'string'}};
const entry = object({requestType: textField('Name from obs_search or GetVersion.'), requestData: anyObject,
  inputVariables: {...vars, description: 'Map request fields to batch variable names.'},
  outputVariables: {...vars, description: 'Map variable names to response fields.'}}, ['requestType']);

async function batch({requests: items, mode = 'serial', haltOnFailure = true, variables, timeoutMs = 60000}) {
  if (mode === 'parallel' && (variables || items.some(row => row.inputVariables || row.outputVariables)))
    throw new Error('Batch variables require serial or frame mode.');
  const options = {executionType: modes[mode], haltOnFailure, ...(variables ? {variables} : {})};
  const rows = await obs.batch(items.map(item => ({requestData: {}, ...item})), options, timeoutMs);
  const failed = rows.some(row => !row.requestStatus.result);
  const images = [];
  for (const row of rows) {
    if (row.requestType === 'GetSourceScreenshot' && row.responseData?.imageData) {
      images.push(...imageResult(row.responseData).content);
      row.responseData = {imageIndex: images.length - 1};
    }
  }
  const response = result({results: rows, executed: rows.length, requested: items.length});
  response.content.push(...images);
  if (failed) response.isError = true;
  return response;
}

async function invoke(type, data) {
  if (type === 'Sleep') {
    if (('sleepFrames' in data) === ('sleepMillis' in data)) throw new Error('Provide either sleepFrames or sleepMillis.');
    return batch({requests: [{requestType: type, requestData: data}], mode: 'sleepFrames' in data ? 'frame' : 'serial', timeoutMs: 600000});
  }
  const response = await obs.call(type, data);
  if (type === 'GetSourceScreenshot') return imageResult(response);
  return result(response ?? {});
}

for (const [type, request] of requests) {
  register(toolName(type), request.description, requestSchema(request), type.startsWith('Get'),
    args => invoke(type, args));
}

register('obs_batch', 'Run ordered, frame-synchronized or parallel OBS requests. Each executed step has an OBS status. Serial failures can leave earlier edits applied.',
  object({requests: {type: 'array', minItems: 1, items: entry}, mode: {enum: Object.keys(modes)},
    haltOnFailure: {type: 'boolean'}, variables: anyObject, timeoutMs: intField(1000, 600000)}, ['requests']), false, batch);

register('obs_call', 'Call an exact WebSocket request by name, including newer requests advertised by the connected app. Use obs_search for documented field names.',
  object({requestType: textField('Case-sensitive OBS request name.'), requestData: anyObject}, ['requestType']),
  false, args => invoke(args.requestType, args.requestData ?? {}));

register('obs_status', 'Inspect program and preview scenes, inputs, video, active outputs and performance in one read.',
  object(), true, async () => {
    const names = ['GetSceneList','GetInputList','GetStudioModeEnabled','GetVideoSettings','GetRecordStatus',
      'GetStreamStatus','GetVirtualCamStatus','GetReplayBufferStatus','GetStats'];
    const rows = await obs.batch(names.map(requestType => ({requestType})), {executionType: 0, haltOnFailure: false});
    const snapshot = {};
    for (const row of rows)
      snapshot[row.requestType] = row.requestStatus.result ? row.responseData : {unavailable: row.requestStatus};
    return result(snapshot);
  });

register('obs_preview', 'Show the current program scene or a named source as an MCP image. The default is a 960-pixel-wide JPEG.',
  object({sourceName: textField('Optional scene or source.'), sourceUuid: textField('Optional source UUID.'), width: intField(8,4096)}),
  true, async ({sourceName, sourceUuid, width = 960}) => {
    if (!sourceName && !sourceUuid) sourceUuid = (await obs.call('GetCurrentProgramScene')).currentProgramSceneUuid;
    return invoke('GetSourceScreenshot', {sourceName, sourceUuid, imageFormat: 'jpg', imageWidth: width});
  });

register('obs_search', 'Search protocol requests, event names, categories, descriptions and enums offline. An exact name returns all fields and restrictions.',
  object({query: {type: 'string'}, kind: {enum: ['request','event','enum']}, offset: intField(0,10000), limit: intField(1,100)}, ['query']),
  true, ({query, kind, offset = 0, limit = 30}) => {
    const term = query.toLowerCase().trim();
    const catalog = [...requests.values(), ...protocol.events, ...protocol.enums].map(item => ({
      name: item.requestType || item.eventType || item.enumType, kind: item.requestType ? 'request' : item.eventType ? 'event' : 'enum', item
    })).filter(row => !kind || row.kind === kind);
    const exact = catalog.find(row => row.name.toLowerCase() === term);
    if (exact) return result(exact.item);
    const hits = catalog.filter(({name, item}) => [name,item.category,item.description].join(' ').toLowerCase().includes(term));
    return result({total: hits.length, items: hits.slice(offset, offset + limit).map(({name,kind,item}) =>
      ({name,kind,category: item.category,summary: item.description?.split('\n')[0]}))});
  });

register('obs_subscribe_events', 'Replace this MCP session’s event subscription. Ordinary groups are enabled initially. Add InputVolumeMeters or SceneItemTransformChanged for high-rate updates. An empty list pauses events.',
  object({groups: {type: 'array', uniqueItems: true, items: {enum: Object.keys(subscriptionBits)}}}, ['groups']), true,
  async ({groups}) => result(await obs.subscribe(groups)));
register('obs_read_events', 'Read up to 512 buffered events from this MCP session. Pass nextCursor as after on the next call. missed indicates overwritten history.',
  object({after: intField(0,Number.MAX_SAFE_INTEGER), limit: intField(1,512), types: {type: 'array', items: {type: 'string'}}}),
  true, async args => result(await obs.events(args)));

const native = [
  ['MonitorControls',
    'Record the selected monitor at its existing display mode into a 3840 × 2160 High-quality Hybrid MP4. Use startTogether with displayUuids to record multiple monitors into separate synchronized files. activeDisplayUuids lists participants and lastFiles maps each display UUID to its file. Pause, resume and stop apply to the entire recording from any participating monitor. Capture lossless full-display PNGs with screenshot. Status includes disk use for the fixed recording folder, MB per minute, display UUIDs and microphones. EnableHiDPI sets up an independent external display for 2× rendering at its existing desktop size and refresh rate. Start, screenshot, expand, collapse, enableHiDPI and reviewCleanup require a display UUID. Status lists displays in desktop order with picker labels (such as Left or Right), desktop coordinates, logical sizes, and actual source pixels. Pause waits for the SSD checkpoint. RevealLatest selects the newest saved video in Finder. ReviewCleanup opens a local confirmation for the chosen scope. Configure one audio setting per call.',
    object({
      action: {enum: ['status','start','startTogether','pause','resume','stop','expand','collapse','configure','screenshot','reviewCleanup','revealLatest','enableHiDPI']},
      displayUuid: textField('Physical display UUID from status.'),
      displayUuids: {type:'array', minItems:2, uniqueItems:true, items:{type:'string', minLength:1}, description:'Connected display UUIDs for startTogether.'},
      scope: {enum: ['today','exceptToday','all'], description: 'Recordings to include in the cleanup confirmation.'},
      systemAudio: {type:'boolean',description:'Include audio played by Mac apps.'},
      microphone: {type:'string',description:'Device ID from status. Empty string turns the microphone off.'}
    }), false],
  ['SourceProperties','Discover editable property names, ranges and device choices for a source, optionally a named filter.', object({sourceName: textField('Source name.'), sourceUuid: textField('Source UUID.'), filterName: textField('Attached filter name.')}),true],
  ['EncoderTypes','List available encoder IDs, display names and codecs.',object(),true],
  ['FrontendState','Inspect preview visibility and paths to the last recording, replay and screenshot.',object(),true],
  ['SetPreview','Set frontend preview visibility.',object({enabled:{type:'boolean'}},['enabled']),false],
  ['SaveCollection','Ask OBS to persist the current scene collection.',object(),false],
  ['ListMenuActions','Find currently available native OBS menu actions and their enabled and checked states.',object({query:{type:'string'}}),true],
  ['TriggerMenuAction','Queue an exact visible menu action from obs_list_menu_actions. A modal dialog may require interaction in OBS.',object({path:textField('Exact path returned by the menu list.')},['path']),false],
  ['ListDialogControls','Inspect visible OBS Qt dialogs, labels, tabs, choices, buttons and editable fields. IDs last for the lifetime of each widget. Inspect again after navigating.',object(),true],
  ['SetDialogControl','Operate a visible enabled OBS dialog control by its inspected ID. Click a button, choose an indexed option, or set a text or numeric value. Apply or Cancel with the dialog’s own button.',object({id:textField('Control ID from obs_list_dialog_controls.'),action:{enum:['click','choose','setText','setNumber']},index:intField(0,2147483647),number:{type:'number'},text:{type:'string'}},['id','action']),false],
  ['CreateCanvas','Create an additional program canvas with even pixel dimensions.', object({name:textField('New canvas name.'),width:{...intField(2,16384),multipleOf:2},height:{...intField(2,16384),multipleOf:2}},['name','width','height']),false],
  ['RemoveCanvas','Remove an additional frontend canvas by UUID.',object({canvasUuid:textField('Canvas UUID.')},['canvasUuid']),false]
];
for (const [op, description, schema, readOnly] of native) {
  register(toolName(op), description, schema, readOnly, async args => {
    const callNative = async requestData => {
      const {responseData} = await obs.call('CallVendorRequest',{vendorName:'studio-control',requestType:op,requestData});
      if (responseData.error) throw new Error(responseData.error);
      return JSON.parse(responseData.json);
    };
    let input = args;
    if (op === 'MonitorControls') {
      if (args.action === 'startTogether') {
        if (!args.displayUuids || args.displayUuid) throw new Error('Pass displayUuids with at least two distinct displays for startTogether.');
        // obs_data arrays transport objects across the native vendor interface.
        input = {action:args.action, members:args.displayUuids.map(displayUuid => ({displayUuid}))};
      } else if (args.displayUuids) throw new Error('displayUuids requires startTogether.');
    }
    let state = await callNative(input);
    if (op === 'MonitorControls' && ['start','startTogether'].includes(args.action)) {
      const deadline = Date.now() + 15000;
      while (state.state === 'starting' && Date.now() < deadline) {
        await new Promise(resolve => setTimeout(resolve, 150));
        state = await callNative({action:'status'});
      }
      if (state.state !== 'recording') throw new Error(state.error || 'Recording did not start. Check monitor status.');
    }
    if (op === 'MonitorControls' && args.action === 'pause') {
      const deadline = Date.now() + 15000;
      while (state.state === 'pausing' && Date.now() < deadline) {
        await delay(120);
        state = await callNative({action:'status'});
      }
      if (state.state !== 'paused') throw new Error(state.error || 'Pause has not finished saving. Check recorder status.');
    }
    if (op === 'MonitorControls' && args.action === 'resume') {
      const deadline = Date.now() + 15000;
      while (state.state === 'resuming' && Date.now() < deadline) {
        await delay(120);
        state = await callNative({action:'status'});
      }
      if (state.state !== 'recording') throw new Error(state.error || 'Recording did not resume. Check monitor status.');
    }
    if (op === 'MonitorControls' && args.action === 'revealLatest') {
      const deadline = Date.now() + 15000;
      while (state.finderPending && Date.now() < deadline) {
        await delay(100);
        state = await callNative({action:'status'});
      }
      if (state.finderPending || state.finderError)
        throw new Error(state.finderError || 'Finder is still opening the recording.');
    }
    if (op === 'MonitorControls' && args.action === 'screenshot') {
      const deadline = Date.now() + 10000;
      while (state.screenshotPending && Date.now() < deadline) {
        await new Promise(resolve => setTimeout(resolve, 150));
        state = await callNative({action:'status',displayUuid:args.displayUuid});
      }
      if (state.screenshotPending || state.screenshotError)
        throw new Error(state.screenshotError || 'Screenshot still pending. Check monitor status.');
    }
    return result(state);
  });
}

register('obs_launch','Open the installed TapeMyDesk.app on this Mac and wait for its authenticated WebSocket server.',
  object(),false,async () => {
    await promisify(execFile)('/usr/bin/open', ['-a',process.env.TAPEMYDESK_APP_PATH || '/Applications/TapeMyDesk.app'], {timeout: 10000});
    for (let i = 0; ; i++) {
      try {
        const version = await obs.call('GetVersion');
        return result({ready:true, obsVersion: version.obsVersion});
      } catch (err) {
        if (i >= 14) throw err;
        await delay(700);
      }
    }
  });

server.setRequestHandler(ListToolsRequestSchema, async () => ({tools: [...tools.values()].map(t => t.definition)}));
server.setRequestHandler(CallToolRequestSchema, async ({params}) => {
  const tool = tools.get(params.name);
  try {
    if (!tool) throw new Error('Unknown tool: ' + params.name);
    const args = params.arguments ?? {};
    if (!tool.validate(args)) throw new Error(ajv.errorsText(tool.validate.errors));
    return await tool.run(args);
  } catch (err) {
    const code = err.code === undefined ? '' : ' (' + err.code + ')';
    return {isError: true, content: [{type: 'text', text: params.name + code + ': ' + err.message}]};
  }
});
const resources = [
  {name:'Capability inventory',uri:'obs://catalog/inventory',mimeType:'text/markdown',file:'./CAPABILITIES.md'},
  {name:'OBS WebSocket protocol',uri:'obs://catalog/protocol',mimeType:'application/json',file:'./protocol/obs-websocket.json'}
];
server.setRequestHandler(ListResourcesRequestSchema, async () => ({resources:resources.map(({file,...resource}) => resource)}));
server.setRequestHandler(ReadResourceRequestSchema, async ({params}) => {
  const resource = resources.find(r => r.uri === params.uri);
  if (!resource) throw new Error('Unknown resource.');
  return {contents:[{uri:resource.uri,mimeType:resource.mimeType,text:await readFile(new URL(resource.file, import.meta.url),'utf8')}]};
});
server.onclose = () => { void obs.close(); };
await server.connect(new StdioServerTransport());
