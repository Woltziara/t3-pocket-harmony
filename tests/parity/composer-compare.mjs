// Node 26, trusted local sources. Run source functions with inert UI and no network.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { stripTypeScriptTypes } from 'node:module'
import { isDeepStrictEqual } from 'node:util'
import { queueFixture, checkQueue, cases, QueueGap } from './queue-save.mjs'

function extract(source, name, indent='') {
  const start = source.search(new RegExp('^'+indent+'(?:export function )?'+name+'\\(', 'm'))
  const end = source.indexOf('\n'+indent+'}', source.indexOf(' {\n',source.indexOf(')',start)))
  if (start < 0 || end < start) throw Error('Review extraction for '+name)
  return source.slice(start,end+indent.length+2).replace(/^export /,'')
}

async function compare(android, harmony) {
  const read = (...parts) => readFileSync(join(...parts),'utf8')
  const state = join(android,'packages/client-runtime/src/state')
  const mobile = join(android,'apps/mobile/src')
  const ets = join(harmony,'entry/src/main/ets')
  const src = read(ets,'pages/Index.ets')
  const wire = await import(pathToFileURL(join(ets,'Wire.ts')))
  const ref = (file,name) => Function('msg',stripTypeScriptTypes(extract(file,name))+'\nreturn '+name)(x=>x)
  const mode = ref(read(state,'composerDispatch.ts'),'resolveComposerDispatchMode')
  const selected = ref(read(mobile,'lib/modelOptions.ts'),'findSelectedModel')
  const workflow = read(state,'threadWorkflows.ts')
  const moves = ref(workflow,'queuedRunMoves')
  const projectionCode = extract(workflow,'getUserQueuedThreadRuns')+'\n'+extract(workflow,'deriveThreadQueueWorkflowState')
  const project = Function('resolveActiveThreadRun','resolveThreadProviderSession','runStopRequested','copySorted',
    stripTypeScriptTypes(projectionCode)+'\nreturn deriveThreadQueueWorkflowState')(
    ()=>null,()=>null,()=>false,(rows,cmp)=>rows.slice().sort(cmp))
  const controls = Function('REMOVE_QUEUED_MESSAGE_ACCESSIBILITY_LABEL','isAttachmentOnlyBootstrapPrompt',
    'assistantCitationsToPlainText','composerFileLinksToPlainText','replaceComposerContextReferences',
    stripTypeScriptTypes(extract(read(mobile,'features/threads/threadQueueControlPresentation.ts'),
      'resolveThreadQueueRowControls'))+'\nreturn resolveThreadQueueRowControls')('',()=>false,x=>x,x=>x,x=>x)
  const editButton = src.match(/\.id\('queue-edit-'\+row.id\).*?\.enabled\((.*)\)$/m)
  if (!editButton) throw Error('Review queue edit button')
  const editEnabled = Function('row','return '+editButton[1])
  const methods = ['sendToQueue','moveQueued','editQueue','queueControl'].map(name=>extract(src,name,'  '))
  const page = Function('util',stripTypeScriptTypes('class Page {\n'+methods.join('\n')+'\n}')+'\nreturn new Page()')({generateRandomUUID:()=>'cmd'})
  let difference = false
  function check(name, expected, actual) {
    const ok = isDeepStrictEqual(expected,actual)
    console.log(JSON.stringify({case:name,expected,actual,ok}))
    if (!ok) difference = true
  }
  for (const running of [false,true]) for (const canSteer of [false,true]) for (const followUpMode of ['queue','steer']) {
    page.thread=()=>({activeRunId:running?'r':''})
    page.canSteer=()=>canSteer
    page.followUpMode=followUpMode
    const queue = page.sendToQueue()
    const cmd=queue?wire.queueText('t','c','m','draft'):wire.sendText('t','c','m','draft',page.thread().activeRunId)
    check('composer '+[running,canSteer,followUpMode],mode({running,canSteer,activeTurnDefault:followUpMode,alternateModifier:false}),
      ({queue_after_active:'queue',steer_active:'steer',start_immediately:'auto'})[cmd.dispatchMode.type])
  }
  const provider={instanceId:'test',models:['old','current'].map(slug=>({
    slug,aliases:slug==='old'?['current','alias']:[],capabilities:{optionDescriptors:[{id:slug}]}
  }))}
  for (const model of ['alias','current','missing']) {
    check('model controls '+model,selected(provider,model)?.capabilities.optionDescriptors??[],
      wire.modelControls([provider],{instanceId:'test',model}))
  }
  const messages=[{notification:{}},{context:{guest:{text:'guest words'}}},{delegatedCompletion:{}},{},{}]
    .map((fields,i)=>({id:'m'+i,threadId:'t',role:'user',text:'text'+i,...fields}))
  const runs=messages.map((m,i)=>({id:'r'+i,userMessageId:m.id,threadId:'t',status:'queued',ordinal:10-i,
    queuePosition:[1,3,0,3,undefined][i]}))
  const data={thread:{id:'t'},messages,runs,turnItems:[],providerTurns:[]}
  const rows=project(data,x=>x).queuedRuns
  page.queued=wire.queuedRuns({projection:data},'t')
  check('queue projection',rows.map(r=>[r.run.id,r.text]),page.queued.map(r=>[r.id,r.text]))
  for (const [i,row] of rows.entries()) {
    const item=page.queued.find(q=>q.id===row.run.id)
    if (!item) continue
    Object.assign(page,{editQueuedId:'',rememberEdit(){},confirmThreadControl(){throw Error('Unexpected confirmation')}})
    const enabled = editEnabled.call(page,item)
    page.editQueue(item)
    check('edit '+row.run.id,controls({busy:false,text:row.text,isGuestMessage:!!row.context?.guest}).canEdit,
      enabled && page.editQueuedId===row.run.id)
    check('edit button '+row.run.id, !row.context?.guest, enabled)
    for (const [j,step] of [-1,1].entries()) {
      let before
      page.sendThreadControl=cmd=>{before=cmd.beforeRunId}
      page.moveQueued(item,step)
      check('move '+row.run.id+' '+step,moves(rows,i,x=>x)[j]?.beforeRunId,before)
    }
  }
  const fixture=await queueFixture(harmony)
  for (const test of cases) await checkQueue(fixture,test)
  console.log(JSON.stringify({queueSave:cases,ok:true}))
  return Number(difference)
}

try {
  process.exitCode=await compare(process.argv[2],process.argv[3])
} catch (err) {
  process.exitCode=err instanceof QueueGap?1:2
  console.error(err.stack)
}
if (process.exitCode===1) console.log('PARITY_DIFFERENCE')
