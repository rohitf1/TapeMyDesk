// Read-only regression checks against a running OBS with a macOS Screen Capture source.
import assert from 'node:assert/strict';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';

const [, , serverPath = 'server.js', requestedSource] = process.argv;
const client = new Client({name: 'obs-inventory-verification', version: '1'});
await client.connect(new StdioClientTransport({
  env: process.env.OBS_CONFIG_PATH ? {OBS_CONFIG_PATH: process.env.OBS_CONFIG_PATH} : {},
  command: process.execPath, args: [serverPath]}));

async function call(name, args = {}) {
  const result = await client.callTool({name, arguments: args});
  assert(!result.isError, result.content[0]?.text);
  return result.structuredContent;
}

try {
  const {inputs} = await call('obs_get_input_list', {inputKind: 'screen_capture'});
  const source = requestedSource ? inputs.find(input => input.inputName === requestedSource) : inputs[0];
  assert(source, 'The live check needs an existing macOS Screen Capture input');
  const inputName = source.inputName;
  const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

  for (let pass = 1; pass <= 3; pass++) {
    const lists = {};
    for (const propertyName of ['display_uuid', 'application', 'window']) {
      const {propertyItems} = await call('obs_get_input_properties_list_property_items', {inputName, propertyName});
      assert.equal(propertyItems[0]?.itemValue, propertyName === 'window' ? 0 : '', propertyName);
      lists[propertyName] = propertyItems;
    }
    const displays = lists.display_uuid.slice(1).map(item => item.itemValue);
    assert(displays.length > 0, 'Screen capture returned no displays');
    assert(displays.every(id => uuid.test(id)), 'Expected a UUID for each display');
    assert.equal(new Set(displays).size, displays.length);

    const {properties} = await call('obs_source_properties', {sourceUuid: source.inputUuid});
    const options = name => properties.find(property => property.name === name).options;
    assert.deepEqual(options('display_uuid').slice(1).map(option => option.value).sort(), [...displays].sort());
    assert.equal(options('display_uuid')[0].value, '');
    assert.equal(options('application')[0].value, '');
    assert.equal(options('window')[0].value, 0);

    const {outputs} = await call('obs_get_output_list');
    assert(outputs.length > 0);
    for (const output of outputs) {
      if (!output.outputActive || !output.outputFlags.OBS_OUTPUT_VIDEO) {
        assert.equal(output.outputWidth, 0);
        assert.equal(output.outputHeight, 0);
      } else {
        assert(output.outputWidth > 0 && output.outputHeight > 0);
      }
    }
    await call('obs_get_version');
    console.log(`Pass ${pass}: ${displays.length} displays, ${outputs.length} outputs, OBS responsive.`);
  }
} finally {
  await client.close();
}
