// Run in the ordinary Node suite. No hardware, account or server needed.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { cases, checkQueue, queueFixture, QueueGap } from './parity/queue-save.mjs'

const root=resolve(import.meta.dirname,'..')
const fixture=await queueFixture(root)
for (const mode of cases) {
  test('queue button: '+mode,()=>checkQueue(fixture,mode))
}

test('the same save scenario rejects a disconnected click for lack of a write', async()=>{
  const source=readFileSync(resolve(root,'entry/src/main/ets/pages/Index.ets'),'utf8')
  const binding=/(Button\('保存修改'\)[^\n]*\n\s*\.onClick\()\(\) => [^\n]+\)$/gm
  assert.equal([...source.matchAll(binding)].length,1,'Review the save-button mutation')
  const mutant=source.replace(binding,'$1() => {})')
  const broken=await queueFixture(root,mutant)
  await assert.rejects(checkQueue(broken), e =>
    e instanceof QueueGap && e.message==='SAVE_NOT_PERSISTED writes=0 reopened="second"')
})
