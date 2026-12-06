import { readFileSync } from 'node:fs';

export const protocol = JSON.parse(readFileSync(new URL('./protocol/obs-websocket.json', import.meta.url)));
export const requests = new Map(protocol.requests.map(item => [item.requestType, item]));
// These four handlers are registered in the pinned C++ dispatcher but omitted from protocol.json.
for (const [target, selectors, settings] of [
  ['Source', 'GetSourceActive', 'sourceSettings'],
  ['SceneItem', 'GetSceneItemEnabled', 'sceneItemSettings']
]) {
  for (const verb of ['Get', 'Set']) {
    const readOnly = verb === 'Get';
    const requestType = verb + target + 'PrivateSettings';
    const selector = requests.get(selectors);
    const field = {valueName: settings, valueType: 'Object', valueDescription: 'Private settings stored by OBS or its plug-ins.', valueOptional: false};
    requests.set(requestType, {
      requestType, category: selector.category,
      description: readOnly ? 'Read internal settings on an existing ' + target + '.' : 'Merge private settings into an existing ' + target + '.',
      requestFields: readOnly ? selector.requestFields : [...selector.requestFields, field],
      responseFields: readOnly ? [field] : []
    });
  }
}
export const object = (properties = {}, required = []) => ({
  type: 'object', properties, required, additionalProperties: false
});
export const textField = description => ({type: 'string', minLength: 1, description});
export const intField = (minimum, maximum) => ({type: 'integer', minimum, maximum});
export const toolName = name => 'obs_' + name.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toLowerCase();

export function requestSchema(request) {
  const properties = {};
  const required = [];
  for (const field of request.requestFields) {
    const {valueName, valueType, valueDescription, valueRestrictions, valueOptional} = field;
    const type = {String: 'string', Number: 'number', Object: 'object', Boolean: 'boolean'}[valueType];
    const schema = {description: [valueDescription, valueRestrictions].filter(Boolean).join('. ')};
    if (type) schema.type = valueDescription.includes('`null`') ? [type, 'null'] : type;
    if (type === 'number' && valueRestrictions) {
      for (const [, sign, raw] of valueRestrictions.matchAll(/(>=|<=)\s*(-?\d+(?:\.\d+)?)/g))
        schema[sign === '>=' ? 'minimum' : 'maximum'] = Number(raw);
    }
    properties[valueName] = schema;
    if (!valueOptional) required.push(valueName);
  }
  return object(properties, required);
}

export const subscriptionBits = Object.fromEntries(
  protocol.enums.find(item => item.enumType === 'EventSubscription').enumIdentifiers
    .filter(item => typeof item.enumValue === 'string' && item.enumValue.includes('<<'))
    .map(item => [item.enumIdentifier, 2 ** Number(item.enumValue.match(/<< (\d+)/)[1])])
);
export const ordinaryEvents = Object.keys(subscriptionBits).filter(name => subscriptionBits[name] < 65536);
