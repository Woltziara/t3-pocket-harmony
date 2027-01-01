import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { studioKeys, studioGroups, orderedStudios, localStudioChange, studioAccess,
  studioUpdate, routeAvailable } from '../entry/src/main/ets/SettingsStudios.ts'
import { settingsEntries, settingsResults } from '../entry/src/main/ets/SettingsIndex.ts'

const ids=['0001','0002','0003','0004'].map(n=>'11111111-1111-1111-1111-11111111'+n)
const entries=ids.map((key,i)=>({key,origin:'https://studio'+i+'.fixture.invalid',
  environmentId:i===1?'B':'A',enabled:i!==3,pinned:i===1}))
const panel=readFileSync(new URL('../entry/src/main/ets/pages/SettingsStudios.ets',import.meta.url),'utf8')
const index=readFileSync(new URL('../entry/src/main/ets/pages/Index.ets',import.meta.url),'utf8')
const studio=readFileSync(new URL('../entry/src/main/ets/Studio.ets',import.meta.url),'utf8')

test('saved Studio ids are unique and alternate addresses stay inside one saved environment',()=>{
  assert.deepEqual(studioKeys(JSON.stringify([...ids,'bad',4,null,ids[1]])),ids)
  assert.deepEqual(studioKeys('missing'),[])
  assert.deepEqual(studioKeys('null'),[])
  assert.deepEqual(studioGroups(entries,ids[2]).map(row=>row.key),[ids[1],ids[2]])
  assert.deepEqual(studioGroups(entries,'').map(row=>row.key),[ids[1],ids[0]])
  assert.deepEqual(orderedStudios(entries,ids[2],-1),[ids[2],ids[1],ids[0],ids[3]])
  assert.deepEqual(orderedStudios(entries,ids[1],1),ids)
  assert.deepEqual(orderedStudios(entries,ids[0],-1),ids)
  assert.deepEqual(orderedStudios(entries,'unknown',1),ids)
  assert.deepEqual(orderedStudios(entries,ids[0],2),ids)
  assert.deepEqual(localStudioChange([ids[1]],entries,ids[0],true),[ids[1],ids[0],ids[2],ids[3]])
  assert.deepEqual(localStudioChange(ids,entries,ids[0],false),[ids[1]])
  assert.throws(()=>localStudioChange(ids,entries,'disappeared',false))
  const unknown=[{...entries[0],environmentId:''},{...entries[1],environmentId:''}]
  assert.equal(studioGroups(unknown,'').length,2)
  assert.deepEqual(localStudioChange([],unknown,ids[0],true),[ids[0]])
})

test('server metadata requires an active verified environment, current grants, unlocked fields and unchanged values',()=>{
  const config={environment:{environmentId:'A',capabilities:{environmentName:true}},
    settings:{environmentName:'QA',environmentIcon:'server'}}
  const scopes=['settings:write','orchestration:read']
  const profile=studioAccess(config,'A',scopes)
  assert.deepEqual(studioUpdate(profile,profile,' renamed ','server'),{patch:{environmentName:'renamed'}})
  assert.deepEqual(studioUpdate(profile,profile,'QA',''),{patch:{environmentIcon:null}})
  assert.deepEqual(studioUpdate(profile,profile,'','cloud'),{patch:{environmentName:'',environmentIcon:'cloud'}})
  for (const grants of [[],['orchestration:read'],['settings:write']]) {
    const readOnly=studioAccess(config,'A',grants)
    assert.equal(readOnly.canRename,false)
    assert.equal(readOnly.canChangeIcon,false)
  }
  assert.equal(studioAccess({...config,environment:{environmentId:'A'}},'A',scopes).canRename,false)
  assert.throws(()=>studioAccess(config,'B',scopes))
  assert.throws(()=>studioUpdate(profile,profile,'QA','server'))
  assert.throws(()=>studioUpdate(profile,profile,'QA','unsupported'))
  assert.throws(()=>studioUpdate(profile,profile,'x'.repeat(65),'server'))
  assert.throws(()=>studioUpdate(profile,profile,'spoof\nlabel','server'))
  assert.throws(()=>studioUpdate({...profile,name:'different'},profile,'office','server'))
  const locked=studioAccess({...config,managedPolicy:{lockedSettings:['environmentName']}},'A',scopes)
  assert.throws(()=>studioUpdate(locked,profile,'new','server'))
  assert.deepEqual(studioUpdate(locked,profile,'QA','cloud'),{patch:{environmentIcon:'cloud'}})
})

test('manual HTTPS routes anonymously preflight before pairing and cannot remove the active connection',()=>{
  const base={origin:entries[0].origin,environmentId:'A',workspaceKey:ids[0]}
  assert.ok(routeAvailable(entries[0],base,'A'))
  for(const change of [{environmentId:'B'},{workspaceKey:ids[1]},{origin:'https://other.invalid'}]) {
    assert.equal(routeAvailable(entries[0],{...base,...change},'A'),false)
  }
  const paths=settingsEntries.map(row=>row.path)
  assert.ok(paths.includes('environments/detail'))
  assert.ok(settingsResults('environments/detail','').some(row=>row.path==='environments/detail/route'))
  assert.ok(settingsResults('','cpolar').some(row=>row.path==='environments/detail/route'))
  assert.match(panel,/const target: Session = \{origin:endpoint,token:'',environmentId:row.environmentId\}/)
  assert.match(panel,/removeIdleStudio\(row.key,active\)/)
  assert.ok(index.indexOf('draft.origin !== expectedOrigin') > 0)
  assert.ok(index.indexOf('draft.origin !== expectedOrigin') < index.indexOf('await login(draft)'))
  assert.ok(index.indexOf('verified.environmentId !== expectedId') < index.indexOf('await login(draft)'))
  assert.ok(index.indexOf('s.environmentId !== expectedId') < index.indexOf('await this.rememberStudio(s)'))
  const helper=studio.slice(studio.indexOf('export async function removeIdleStudio(')).split('\n}')[0]
  assert.match(helper,/current\?\.workspaceKey !== active/)
  assert.match(helper,/await removeSession\(key\)/)
  assert.doesNotMatch(helper,/forget\(|removeSession\(\)/)
  assert.match(index,/this.disabledStudios\(\).includes\(key\)/)
})
