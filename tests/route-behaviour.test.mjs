import {draftPreviewKind,attachmentPreviewKind} from '../entry/src/main/ets/pages/AuxiliaryPreview.ts'
import test from 'node:test'
import assert from 'node:assert/strict'
import {threadLocation,workflowLocation,settingsLocation,remoteDestination} from '../entry/src/main/ets/ThreadLinks.ts'
import {activeWatches,watchKey,threadTree,validGroupName,workflowClusters,toolReference} from '../entry/src/main/ets/Wire.ts'
import {limitPace,periodTotals,filteredUsage,rankedUsage,annualStats} from '../entry/src/main/ets/UsageView.ts'
import {sourceForm,usageSourceChange,removedSource} from '../entry/src/main/ets/UsageSource.ts'

test('legacy and current native thread ids retain slash segments, hosted segments decode once',()=>{
  assert.deepEqual(threadLocation('t3-thread://v1/saved/3'),{environment:'',id:'saved/3'})
  assert.deepEqual(threadLocation('t3-thread://v2/env:52/saved/3'),{environment:'env:52',id:'saved/3'})
  assert.deepEqual(threadLocation('https://app.t3.codes/threads/env%3A52/saved%2F3'),{environment:'env:52',id:'saved/3'})
  for(const url of ['t3-thread://v3/e/t','https://app.t3.codes.evil/threads/e/t',
    't3-thread://v2//no-environment','https://app.t3.codes/threads/m/%', 't3-thread://v2/en/s?q=v',
    'https://app.t3.codes/threads/a/t%0D','t3-thread://v2/en/../../f','t3-thread://v2/%/','https://app.t3.codes/threads/a/%00'])
    assert.equal(threadLocation(url),undefined)
})

test('group name rejects trimmed blanks, control characters and overflow',()=>{
  for (const v of ['\r','\u0080','\u0001','   ','z'.repeat(81)])assert.equal(validGroupName(v),false)
  assert.equal(validGroupName('跨项目组'),true)
  assert.equal(validGroupName('R'.repeat(80)),true)
})

test('nested subagents preserve order, never follow cycles, archives, side chats or detached links',()=>{
  const agent=(id,parentThreadId)=>({id,lineage:{relationshipToParent:'subagent',parentThreadId}})
  const rows=[agent('A','C'),agent('C','B'),agent('B','A'),agent('E','A'),
    {...agent('F','A'),archivedAt:'2025-02'},agent('H','F'),{id:'D',lineage:{parentThreadId:'A',sideChat:true}},
    {...agent('G','A'),deletedAt:'x'},agent('B','A')]
  assert.deepEqual(threadTree('A',rows).map(t=>t.id),['B','C','E'])
  assert.deepEqual(threadTree('other',rows),[])
})

test('workflow normalization respects linked starts, fast queues under 1000ms, overlaps, retries and run identity',()=>{
  const row=(name,at,length,kind='step',attempts=1)=>({name,kind,status:'completed',attempts,
    startedAt:new Date(at).toISOString(),endedAt:new Date(at+length).toISOString()})
  const detail={run:{runId:'parent'},children:[{parentRunId:'parent',parentStep:'job'}],
    steps:[row('job/start',1,8),row('init',10,980),row('slot',1000,9,'queue'),row('sync',1100,1000),
      row('worker',1200,1500,'agent'),row('retry',2800,50,'step',2),row('job',3100,150,'wait')]}
  assert.deepEqual(workflowClusters(detail).map(row=>[row.kind,row.names]),[
    ['quick',['init','slot']],['together',['sync','worker']],['step',['retry']],['step',['job']]])
  const cross={...detail,children:[{parentRunId:'another',parentStep:'job'}]}
  assert.equal(workflowClusters(cross)[0].names[0],'job/start')
})

test('account management never exposes a saved credential to form state, rejects wrong scope, locked source and stale writes',()=>{
  const fixture={kind:'http',url:'https://usage.invalid/source',label:'synthetic',enabled:true,managementKey:{valueRedacted:true}}
  const data={environment:{environmentId:'qa'},settings:{usageLimitSources:{s:fixture}}}
  const permissions=['settings:write','orchestration:read']
  const view=sourceForm(data,'qa','s',permissions)
  assert.deepEqual(view,{label:'synthetic',writable:true,enabled:true,kind:'http'})
  assert.equal(sourceForm(data,'qa','s',[]).writable,false)
  for (const key of ['__proto__','toString','constructor','nonexistent','']) assert.throws(()=>sourceForm(data,'qa',key,permissions))
  const next=(v,env='qa',del=false)=>usageSourceChange(v,env,'s',permissions,view,' QA ',false,del)
  assert.throws(()=>next(data,'other'))
  for(const path of ['usageLimitSources','usageLimitSources.s','usageLimitSources.s.enabled'])
    assert.throws(()=>next({...data,managedPolicy:{lockedSettings:[path]}}))
  const changed=next(data)
  assert.deepEqual(changed.patch.usageLimitSources.s,{...fixture,enabled:false,label:'QA'})
  assert.throws(()=>next({...data,settings:changed.patch}))
  assert.deepEqual(next(data,'qa',true),{patch:{usageLimitSources:{s:null}}})
  assert.equal(removedSource({...data,settings:{usageLimitSources:{}}},'qa','s'),true)
  assert.equal(removedSource({...data,settings:{}},'qa','s'),false)
  assert.equal(fixture.enabled,true)
})

test('daily and hourly cost and token series never leak across providers or model selections',()=>{
  const make=(provider,model,day,costUsd,unpricedRecords=0)=>({provider,model,day,costUsd,unpricedRecords,
    totals:{uncachedInputTokens:1,cachedInputTokens:2,cacheCreationTokens:4,outputTokens:5}})
  const summary={buckets:[make('A','x','01',.5),make('A','y','01',.5,1),make('B','x','02',9)]}
  const rows=periodTotals(filteredUsage(summary,'A','').buckets)
  assert.deepEqual(rows,[{key:'01',cost:1,tokens:24,partial:true}])
  assert.deepEqual(periodTotals(filteredUsage(summary,'unknown','').buckets),[])
  assert.equal(filteredUsage(summary,'A','x').buckets.length,1)
  assert.equal(periodTotals(summary.buckets.map((r,i)=>({...r,hourStart:String(i)}))).length,3)
  const models=[{name:'tiny',tokens:50,cost:1},{name:'expensive',tokens:1,cost:81}]
  assert.equal(rankedUsage(models,'cost')[0].name,'expensive')
  assert.equal(rankedUsage(models,'tokens')[0].name,'tiny')
  assert.equal(models[0].name,'tiny')
})

test('year view uses distinct sessions and local days; excludes untyped prompts and invalid dates',()=>{
  const days=[31,30,31,33]
  const history={threads:['T','U'],models:[{name:'fixture'}],prompts:days.map((d,i)=>({at:new Date(2026,11,d,8).getTime(),m:0,t:i%2,phone:1,f:'other'}))}
  history.prompts.push({t:0,at:1,untyped:1},{t:1,at:NaN},{t:3,at:1})
  assert.deepEqual(annualStats(history),{messages:4,days:3,sessions:2,model:'fixture',mobile:4,peakHour:8,longest:2})
})

test('embedded tool output must match qualified server, tool, UI scheme and bounded envelope',()=>{
  const ref={attachmentId:'a',server:'qa.tools',tool:'view',resourceUri:'ui://qa/hub'}
  const obj={t3McpApp:ref}
  assert.deepEqual(toolReference(obj,'qa.tools.view'),ref)
  assert.deepEqual(toolReference({content:[{text:JSON.stringify(obj)}]},'mcp__qa_tools__view'),ref)
  assert.equal(toolReference(obj,'qa.tools.other'),undefined)
  assert.equal(toolReference({t3McpApp:{...ref,resourceUri:'http://unsafe.invalid'}},'qa.tools.view'),undefined)
  assert.equal(toolReference({structuredContent:[],...obj},'qa.tools.view'),undefined)
  assert.equal(toolReference(obj,'view'),undefined)
  assert.equal(toolReference(obj,'qa.tools.view',100),undefined)
})

test('limit pacing clamps the window and applies the Android five point tolerance on both sides',()=>{
  const t=Date.parse('2026-01-03T09:00:00Z'), end='2026-01-03T09:30:00Z'
  assert.equal(limitPace(end,60,44,t),'快于进度')
  assert.equal(limitPace(end,60,56,t),'慢于进度')
  for(const left of [45,50,55])assert.equal(limitPace(end,60,left,t),'符合进度')
  assert.equal(limitPace(end,0,0,t),'')
  assert.equal(limitPace('invalid',30,50,t),'')
  assert.equal(limitPace(end,60,100,t-86400000),'符合进度')
})

test('workflow URI requires its own environment and one run identifier',()=>{
  const prefix='https://app.t3.codes/workflows/'
  assert.deepEqual(workflowLocation(prefix+'env%3A1/build%3A2'),{environment:'env:1',id:'build:2'})
  for (const path of ['a/b%2Fc','/r','a/..','a/r?t=1','a/b/c','a/%00','a/%']) {
    assert.equal(workflowLocation(prefix+path),undefined)
  }
  assert.equal(workflowLocation('https://app.t3.codes/threads/env/run'),undefined)
})

test('PR watches retain scoped IDs and prioritize blocked work over completed checks',()=>{
  const item={host:'Forge.TEST',repository:'Me/Example',number:1,watch:{}}
  const rows=[undefined,{state:'merged'},{state:'open',reviewDecision:'approved',checksState:'passing'},
    {state:'open'},{state:'open',isDraft:true},{state:'open',checksState:'failing'},
    {state:'open',reviewDecision:'changes-requested'},{state:'open',mergeability:'conflicting'}]
    .map((snapshot,index)=>({...item,number:index+1,snapshot}))
  const watches=activeWatches([...rows,{...item,watch:false},{...item,source:'stack-dismissed'}])
  assert.deepEqual(watches.map(row=>row.number),[8,7,6,5,4,3,2,1])
  assert.equal(watchKey(item),'pull-request-watch:forge.test/me/example#1')
  assert.equal(rows[0].number,1)
})

test('draft files preview locally before upload without changing the wire descriptor',()=>{
  for (const [ext,kind] of Object.entries({mp3:'audio',png:'image',epub:'epub',PDF:'pdf',txt:'text',html:'html',exe:''})) {
    const info={name:'QA.'+ext,type:'file',mimeType:'application/octet-stream',sizeBytes:500}
    assert.equal(draftPreviewKind(info,500),kind)
    assert.equal(draftPreviewKind(info,501),'')
    assert.equal(attachmentPreviewKind(info),'')
    assert.equal(info.id,undefined)
  }
})

test('hosted preference aliases point only to the registered settings pages',()=>{
  const base='https://app.t3.codes/settings/'
  for (const path of ['new-threads','agent-behavior']) assert.equal(settingsLocation(base+path),'threads/server')
  assert.equal(settingsLocation(base+'project-grouping'),'general')
  for (const suffix of ['project-grouping/','new-threads#stale','../pair','agent-behavior?confirm=true','other'])
    assert.equal(settingsLocation(base+suffix),undefined)
})

test('add-project destination links scope only a reviewed HTTPS source, never a save or clone command',()=>{
  const prefix='https://app.t3.codes/new/add-project/destination?environmentId=qa&remoteUrl='
  const url='https://fixture.invalid/qa/nested.git'
  assert.deepEqual(remoteDestination(prefix+encodeURIComponent(url)),{environment:'qa',url})
  for (const input of ['https://u@fixture.invalid/qa/repo','file:///tmp/qa','ssh://git@fixture.invalid/qa/test',
    'https://fixture.invalid/qa/test?key=qa','https://fixture.invalid/qa/test#x','https://fixture.invalid/qa/test\n']) {
    assert.equal(remoteDestination(prefix+encodeURIComponent(input)),undefined)
  }
  for (const extra of ['&environmentId=other','&remoteUrl=http://x/qa/ok','&clone=true','&overwrite=true','%']) {
    assert.equal(remoteDestination(prefix+encodeURIComponent(url)+extra),undefined)
  }
})
