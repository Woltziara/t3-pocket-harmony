import assert from 'node:assert/strict'
import test from 'node:test'
import { SettingsMock } from './settings-fixture.ts'
import { discoveryItems, discoverySection, discoveryMethod, generatorItems } from '../entry/src/main/ets/SettingsDiscovery.ts'
import { settingsEntries } from '../entry/src/main/ets/SettingsIndex.ts'

function read(server,tag,input={}) {
  let result
  const fail=() => { throw new Error('rejected') }
  const ok=value=>{ result=value }
  assert.equal(server.serve(tag,input,{send:ok},ok,fail,x=>x),true)
  return result
}

test('each registered Studio page can decode a synthetic read, retaining previous QA fields',()=>{
  const server=new SettingsMock()
  const legacy={environment:{environmentId:'qa',capabilities:{issues:true}},
    providers:[{instanceId:'codex',displayName:'Original',models:[{slug:'gpt-5.4',name:'Fixture model'}]}],
    usageLimitSources:[{id:'original'}],settings:{enableDeviceSupport:true}}
  const original=structuredClone(legacy)
  const config=server.config(legacy)
  assert.deepEqual(original,legacy)
  assert.equal(config.environment.capabilities.issues,true)
  assert.equal(config.providers[0].displayName,'Original')
  assert.deepEqual(config.usageLimitSources,legacy.usageLimitSources)
  assert.equal(config.settings.enableDeviceSupport,true)
  const paths=settingsEntries.map(x=>x.path).filter(discoverySection)
  assert.ok(paths.length>=16)
  for(const section of paths) {
    const method=discoveryMethod(section)
    const response=section==='voice/advanced/models'?server.speechModels():
      method==='server.getConfig'?config:read(server,method)
    const rows=discoveryItems(response,section,'qa')
    assert.ok(rows.length,section)
    for(const row of rows) assert.ok(row.title && !row.details.join(' ').includes('undefined'),section)
  }
  assert.equal(server.serve('server.updateSettings',{},null,()=>{},()=>{},x=>x),false)
})

test('native and text generator lists accept fixture ids and reject stale selectors',()=>{
  const server=new SettingsMock()
  const native='server.listAcpRegistrySessions'
  const input={instanceId:'codex',projectId:'p0'}
  const first=read(server,native,input)
  assert.equal(first.sessions[0].title,'QA history one')
  assert.equal(read(server,native,{...input,cursor:first.nextCursor}).sessions[0].title,'QA history two')
  assert.throws(()=>read(server,native,{...input,cursor:'invalid'}))
  assert.throws(()=>read(server,native,{...input,projectId:'production'}))
  const generator='server.listTextGeneratorModels'
  assert.equal(generatorItems(read(server,generator,{id:'qa-generator',refresh:false}))[0].title,'Fixture writer')
  assert.throws(()=>read(server,generator,{id:'qa-generator',refresh:true}))
})
