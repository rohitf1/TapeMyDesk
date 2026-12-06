import test from 'node:test';
import {execFileSync} from 'node:child_process';
import {mkdtempSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

test('monitor cleanup scopes and disk usage on macOS', {skip:process.platform !== 'darwin'}, t => {
  const temp = mkdtempSync(join(tmpdir(), 'obs-storage-test-'));
  t.after(() => rmSync(temp, {recursive:true, force:true}));
  const program = join(temp, 'storage-test');
  const testSource = fileURLToPath(new URL('./monitor-storage.mm', import.meta.url));
  const source = fileURLToPath(new URL('../../obs-studio/plugins/obs-websocket/src/MonitorRecordingStorage.mm', import.meta.url));
  execFileSync('xcrun', ['clang++', '-std=c++17', '-fobjc-arc', '-framework', 'Foundation', testSource, source, '-o', program]);
  execFileSync(program);
});
