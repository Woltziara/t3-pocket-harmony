import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { discoverySection, discoveryScope, discoveryMethod, discoveryItems, sharingItems,
  catalogEntries, speechItems, diagnosticItems, generatorItems } from '../entry/src/main/ets/SettingsDiscovery.ts'
import { settingsEntries, settingsResults } from '../entry/src/main/ets/SettingsIndex.ts'

const catalog = {
  environment:{environmentId:'A',label:'Test'},
  providers:[{instanceId:'codex',driver:'codex',displayName:'One',enabled:true,installed:true,status:'ready',
    nativeSessions:{canList:true},auth:{status:'authenticated',email:'private@example.com'},
    models:[{slug:'alpha',name:'A1'},{slug:'beta',name:'B1',isLegacy:true}]},
    {instanceId:'two',driver:'codex',displayName:'Other',enabled:false,installed:false,status:'disabled',models:[]}],
  settings:{workflowsEnabled:false,threadGroupsEnabled:true,autoUpdateProviders:false,speechModelId:'en-01',
    textGenerators:{a:{enabled:true,kind:'openai',label:'Primary',apiKey:'do-not-render',baseUrl:'https://private.example'}}}
}

test('catalog projects only public settings fields and validates the selected environment', () => {
  assert.throws(() => catalogEntries(catalog,'providers/models','B'))
  const accounts = catalogEntries(catalog,'providers/environments','A')
  assert.deepEqual(accounts.map(row => row.action),['sessions',''])
  assert.equal(accounts[0].identifier,'codex')
  assert.ok(!JSON.stringify(accounts).includes('private@example.com'))
  const models = catalogEntries(catalog,'providers/models','A')
  assert.deepEqual(models.map(row => row.identifier),['alpha','beta'])
  const text = catalogEntries(catalog,'providers/text','A')
  assert.equal(text[0].action,'generatorModels')
  assert.ok(!JSON.stringify(text).includes('private.example'))
  assert.ok(!JSON.stringify(text).includes('do-not-render'))
  assert.deepEqual(catalogEntries(catalog,'labs','A').map(x => x.note),['已开启','已关闭'])
  assert.equal(catalogEntries(catalog,'voice/advanced','A')[0].note,'en-01')
  assert.throws(() => catalogEntries({environment:catalog.environment},'labs','A'))
})

test('permissions snapshot retains effective scopes and omits identifiers, approval requests and expired links', () => {
  const data = { type:'snapshot',payload:{
    clientSessions:[{client:{label:'QA tablet',deviceType:'tablet',ipAddress:'private-address'},
      scopes:['access:write'],permissions:[],expiresAt:'2027-03-01',issuedAt:'2026-01-01',
      current:true,connected:true,sessionId:'sensitive-id',proofKeyThumbprint:'sensitive-thumb'}],
    pairingLinks:[{label:'old',expiresAt:'2000-03-01'},{label:'fixture',expiresAt:'2099-01-01',
        createdAt:'2026-01-01',connectDeviceRequest:{verificationCode:'sensitive-value'}}]
  }}
  const rows = sharingItems(data)
  assert.deepEqual(rows.map(item => item.title),['QA tablet · 当前设备','fixture'])
  assert.doesNotMatch(JSON.stringify(rows),/sensitive|private-address|access:write|verificationCode/)
  assert.throws(() => sharingItems({type:'clientRemoved'}))
  assert.equal(discoveryScope('access/clients'),'access:read')
  assert.equal(discoveryScope('environments/linked'),'access:read')
  assert.equal(discoveryScope('about/diagnostics/trace'),'diagnostics:read')
})

test('source-control, trackers and gateway do not expose credential fields', () => {
  const host = {versionControlSystems:[],sourceControlProviders:[{label:'GitHub',kind:'github',status:'available',
    auth:{status:'authenticated',account:{value:'user'},host:{value:'github.com'}}}]}
  assert.match(JSON.stringify(discoveryItems(host,'code/hosts','A')),/github\.com/)
  const tracker = {trackers:[{displayName:'Linear',connected:true,account:'user',scopes:[{name:'A'}],
    fields:{secret:'omit-me'}}]}
  const single = discoveryItems(tracker,'code/issues','A')
  assert.ok(single[0].details.includes('A'))
  assert.doesNotMatch(JSON.stringify(single),/omit-me/)
  const links = discoveryItems({links:[{label:'QA host',status:'unreachable',urls:['private-endpoint'],
    lastError:'unfiltered message',linkedAt:'t0',expiresAt:'t1',access:'read'}]},'environments/linked','A')
  assert.doesNotMatch(JSON.stringify(links),/private-endpoint|unfiltered message/)
  assert.throws(() => discoveryItems({},'tools/servers','A'))
  const servers = discoveryItems({enabled:true,servers:[{name:'Safe',signIn:'signed-in',unavailable:'secret-path'}]},'tools/servers','A')
  assert.doesNotMatch(JSON.stringify(servers),/secret-path/)
})

test('diagnostics and speech expose stats, not raw traces or filesystem paths', () => {
  const diagnostic = diagnosticItems({recordCount:37,failureCount:1,slowSpanCount:2,
    parseErrorCount:0,readAt:'2026-02-01',latestFailures:[{detail:'raw-log'}],traceFilePath:'private-path'})
  assert.doesNotMatch(JSON.stringify(diagnostic),/raw-log|private-path/)
  assert.equal(diagnostic.length,5)
  assert.throws(() => diagnosticItems({recordCount:'n/a'}))
  const models = speechItems({models:[{id:'f',name:'Speech',size:1048576,languages:['en','zh'],
    linkedFrom:'private-path',state:'installed',active:true,recommended:true,supportsStreaming:true}]})
  assert.equal(models[0].identifier,'f')
  assert.match(models[0].note,/使用中/)
  assert.doesNotMatch(JSON.stringify(models),/private-path/)
  assert.equal(generatorItems({models:[{id:'exact-id',name:'Text'}]})[0].identifier,'exact-id')
})

test('registered discovery paths use scope-gated reads with one explicit settings mutation and are searchable from Settings', () => {
  const sections = settingsEntries.filter(item => discoverySection(item.path))
  const methods = sections.map(entry => discoveryMethod(entry.path))
  for (const method of ['server.getConfig','server.discoverSourceControl','issueTrackers.list','server.getTraceDiagnostics',
    'subscribeAuthAccess','peerLinks.list','mcpGateway.servers']) assert.ok(methods.includes(method))
  assert.ok(sections.every(entry => settingsResults('',entry.title).some(match => match.path === entry.path)))
  const component = readFileSync(new URL('../entry/src/main/ets/pages/SettingsDiscoveryView.ets',import.meta.url),'utf8')
  assert.deepEqual(component.match(/await taskWrite[^\n]*/g),["await taskWrite(target,'server.updateSettings',payload)"])
  assert.match(component,/this\.confirmSwitch\(row\)/)
  assert.ok(component.indexOf('switchPayload(latest,') < component.indexOf('await taskWrite('))
  assert.ok(component.indexOf('const after = await studioRead(') > component.indexOf('await taskWrite('))
  assert.doesNotMatch(component,/terminalWrite|createPairing|relay\.write|TextGeneratorModels.*test:true/)
  assert.ok(component.indexOf('if (!grants.includes(scope))') < component.indexOf('studioRead(target,'))
  assert.match(component,/if \(version !== this.request\) return/)
})

import {switchPayload} from '../entry/src/main/ets/SettingsDiscovery.ts'

test('Studio edits require a current environment, allowed page, fresh value and write scope', () => {
  const state = {...catalog,settings:{keepAwakeWhileAgentsWork:false,enableAgentDeviceAccess:true,
    fastWorktreeCheckout:true,backgroundCompactionEnabled:true,threadGroupsEnabled:true}}
  const grants = ['settings:write','orchestration:read']
  const flip = (data = state,section = 'maintenance',id = 'A',scopes = grants,
    field = 'keepAwakeWhileAgentsWork',value = false) => switchPayload(data,section,id,scopes,field,value)
  assert.deepEqual(flip(),{patch:{keepAwakeWhileAgentsWork:true}})
  assert.throws(() => flip(state,'maintenance','other'))
  assert.throws(() => flip(state,'maintenance','A',['orchestration:read']))
  assert.throws(() => flip(state,'maintenance','A',['settings:write']))
  assert.throws(() => flip(state,'maintenance','A',grants,'keepAwakeWhileAgentsWork',true))
  assert.throws(() => flip(state,'labs'))
  assert.throws(() => flip(state,'threads/server','A',grants,'enableAgentDeviceAccess',true))
  assert.throws(() => flip(state,'maintenance','A',grants,'__proto__'))
  for (const path of ['keepAwakeWhileAgentsWork','keepAwakeWhileAgentsWork.subkey']) {
    assert.throws(() => flip({...state,managedPolicy:{lockedSettings:[path]}}))
  }
  assert.throws(() => flip(state,'worktrees','A',grants,'fastWorktreeCheckout',true))
  const supported = {...state,environment:{...state.environment,capabilities:{fastWorktreeCheckout:true}}}
  assert.deepEqual(flip(supported,'worktrees','A',grants,'fastWorktreeCheckout',true),{patch:{fastWorktreeCheckout:false}})
  assert.throws(() => flip(state,'labs','A',grants,'threadGroupsEnabled',true))
  assert.deepEqual(flip(state,'labs','A',grants,'backgroundCompactionEnabled',true),{patch:{backgroundCompactionEnabled:false}})
})

import { modelPayload } from '../entry/src/main/ets/SettingsDiscovery.ts'

test('mobile model actions patch the specific provider and remove its old alias without touching the other provider', () => {
  const profile = structuredClone(catalog)
  profile.providers[0].models[0].aliases = ['old']
  profile.providers[1].enabled = true
  profile.providers[1].models = [{slug:'alpha',name:'A1'}]
  profile.settings.favorites = [{provider:'codex',model:'old'},{provider:'two',model:'alpha'}]
  profile.settings.providerModelPreferences = {codex:{hiddenModels:['alpha']}}
  const list = data => catalogEntries(data,'providers/models','A')
  const [first,second,third] = list(profile)
  assert.deepEqual([first.favorite,first.hidden,third.favorite,third.hidden],[true,true,true,false])
  const update = (row,star,data=profile,scope=['settings:write','orchestration:read']) =>
    modelPayload(data,'providers/models','A',scope,row,star)
  assert.deepEqual(update(first,true),{patch:{setModelFavorites:[
    {provider:'codex',model:'alpha',favorite:false},{provider:'codex',model:'old',favorite:false}]}})
  assert.deepEqual(update(third,false),{patch:{setModelsHidden:[{provider:'two',model:'alpha',hidden:true}]}})
  assert.deepEqual(update(second,true),{patch:{setModelFavorites:[{provider:'codex',model:'beta',favorite:true}]}})
  assert.throws(() => update(first,false,profile,['orchestration:read']))
  assert.throws(() => update(first,true,{...profile,managedPolicy:{lockedSettings:['favorites']}}))
  assert.throws(() => update(first,false,{...profile,managedPolicy:{lockedSettings:['providerModelPreferences.codex']}}))
  profile.settings.favorites = []
  assert.throws(() => update(first,true))
  profile.settings.favorites = null
  profile.settings.providerModelPreferences = null
  assert.equal(list(profile)[0].action,'')
})

import { selectionPayload } from '../entry/src/main/ets/SettingsDiscovery.ts'

test('model choices respect current Studio capability, managed paths, scope and stale selections', () => {
  const env = structuredClone(catalog)
  const caps = ['orchestration:read','settings:write']
  const list = () => catalogEntries(env,'code/models','A')
  const [writer,guide] = list()
  assert.equal(writer.choices.length,2)
  const option = writer.choices[1]
  const write = (row = writer,value = option,grants = caps) => selectionPayload(env,'code/models','A',grants,row,value)
  assert.deepEqual(write(),{patch:{sourceControlWriterModelSelection:{instanceId:'codex',model:'beta'}}})
  assert.deepEqual(write(guide),{patch:{reviewGuideModelSelection:{instanceId:'codex',model:'beta'}}})
  assert.throws(() => write(writer,option,['orchestration:read']))
  assert.throws(() => write(writer,{...option,providerCode:'two'}))
  assert.throws(() => write(writer,{...option,identifier:'missing'}))
  assert.throws(() => write({...writer,identifier:'enableAgentDeviceAccess'}))
  env.providers[0].investigatesCheckout = false
  assert.throws(() => write(guide))
  env.providers[0].supportsTextGeneration = false
  assert.throws(() => write())
  const defaults = catalogEntries(env,'threads/server','A')
  assert.equal(defaults[0].choices.length,2)
  assert.equal(defaults[2].choices.length,0)
  assert.deepEqual(selectionPayload(env,'threads/server','A',caps,defaults[0],option),
    {patch:{defaultModelSelection:{instanceId:'codex',model:'beta'}}})
  env.providers[0].supportsTextGeneration = true
  env.managedPolicy = {lockedSettings:['sourceControlWriterModelSelection.model']}
  assert.throws(() => write())
  delete env.managedPolicy
  env.settings.sourceControlWriterModelSelection = {instanceId:'codex',model:'alpha'}
  assert.throws(() => write())
  env.providers[0].availability = 'unavailable'
  assert.equal(list()[0].choices.length,0)
})
