// Node 26. Execute the real ArkUI queue builder and event bindings with inert
// layout primitives. Only trusted local checkouts. No device, login or network.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { stripTypeScriptTypes } from 'node:module'
import { randomUUID } from 'node:crypto'

export class QueueGap extends Error {}
function requireOutcome(ok, message) {
  if (!ok) throw new QueueGap(message)
}

function method(source, name) {
  const start = source.search(new RegExp('^  (?:async )?' + name + '\\(', 'm'))
  assert(start >= 0, 'Review method extraction: ' + name)
  const end = source.indexOf('\n  }', start)
  assert(end > start, 'Unclosed method: ' + name)
  return source.slice(start, end + 4)
}

// Only structural containers are elided. Retain branches, row iteration,
// enabled states, text changes and onClick handlers including empty ones.
function queueBuilder(source) {
  const builder = method(source, 'queueView')
    .replace(/^(\s*)(?:Column|Scroll|Row)\(.*\) \{$/gm, '$1{')
    .replace(/^(\s*)\}\.width\(.*$/gm, '$1}')
  assert(builder.includes('ForEach(') && builder.includes('TextArea('), 'Review queue builder')
  return builder
}

export async function queueFixture(root, sourceOverride) {
  const dir = join(root, 'entry/src/main/ets')
  const source = sourceOverride ?? readFileSync(join(dir, 'pages/Index.ets'), 'utf8')
  const studio = readFileSync(join(dir, 'Studio.ets'), 'utf8')
  const { frame, receipt, modelCaption, queuedRuns } = await import(pathToFileURL(join(dir, 'Wire.ts')))
  const { acceptSnapshot } = await import(pathToFileURL(join(dir, 'Recovery.ts')))
  const dispatch = studio.match(/^export async function dispatch\([\s\S]*?^}/m)?.[0]
  assert(dispatch, 'Review Studio dispatch adapter')
  const methods = ['draftKey','rememberEdit','recallEdit','discardEdit','editQueue',
    'queueControl','confirmThreadControl','sendThreadControl','canStopAgent']
  const code = dispatch.replace(/^export /, '') + '\nclass Page {\n' +
    methods.map(name => method(source, name)).join('\n') + '\n' + queueBuilder(source) + '\n}'
  const js = stripTypeScriptTypes(code)
  class CommandRejected extends Error {}
  return function scenario() {
    // Independent store. A fresh page never sees old component state or draft cache.
    const store = [{id:'q1', text:'first'}, {id:'q2', text:'second'}]
    const writes = []
    const readQueue = () => queuedRuns({projection:{
      thread:{id:'thread'},
      runs:store.map((row,i)=>({id:row.id, threadId:'thread', status:'queued',
        queuePosition:i, queueHeld:true, userMessageId:'m'+i})),
      messages:store.map((row,i)=>({id:'m'+i, threadId:'thread', role:'user', text:row.text}))
    }},'thread')
    let dialog, controls, reject = false
    const control = (kind, value) => {
      const item = {kind, value, enabled:true}
      controls.push(item)
      const chain = new Proxy({}, {get: (_, key) => arg => {
        item[key] = arg
        return chain
      }})
      return chain
    }
    const bindings = {
      Button: label => control('button',label), TextArea: arg => control('editor',arg.text),
      Text: value => control('text',value), ForEach: (rows, render) => rows.forEach(render),
      ink:0, fill:0, grey:0, accent:0, amber:0, TextOverflow:{}, HorizontalAlign:{},
      modelCaption, util:{generateRandomUUID:randomUUID}, acceptSnapshot, frame, CommandRejected,
      describe:async()=>{}, fetchShell:async()=>({threads:[{id:'thread'}]}),
      fetchFeed:async()=>({queued:readQueue()}),
      rpc:async (_, raw, kind) => {
        const request = JSON.parse(raw)
        const cmd = request.payload
        writes.push(cmd)
        if (reject) throw new CommandRejected('fixture refused')
        const row = store.find(item => item.id === cmd.runId)
        if (!row || kind !== 'dispatch' || request.tag !== 'orchestration.dispatchCommand' ||
            cmd.threadId !== 'thread' || !cmd.commandId || cmd.type !== 'queued-run.edit')
          throw new CommandRejected('Wrong edit target or command')
        row.text = cmd.text
        assert.equal(receipt(JSON.stringify({_tag:'Exit',requestId:request.id,
          exit:{_tag:'Success',value:{sequence:writes.length}}})), 'ok')
      }
    }
    const Page = Function(...Object.keys(bindings), js + '\nreturn Page')(...Object.values(bindings))
    function open() {
      const page = Object.assign(new Page(), {
        session:{workspaceKey:'fixture'},current:'thread',active:true,offline:false,pending:false,
        editQueuedId:'',editQueuedText:'',queueExpanded:false,queuedDrafts:new Map(),
        queued:readQueue(),queuedModels(){},sync(){this.queued=readQueue()},
        getUIContext:()=>({showAlertDialog:opts=>{dialog=opts}})
      })
      function find(key) {
        controls=[]
        page.queueView()
        const matches=controls.filter(c=>c.id===key || c.value===key)
        requireOutcome(matches.length===1,'Missing or ambiguous queue control '+key)
        return matches[0]
      }
      function click(key) {
        const button=find(key)
        requireOutcome(button.enabled && typeof button.onClick==='function','Cannot click '+key)
        button.onClick()
      }
      click('查看队列 · 2')
      click('queue-edit-q2')
      const input=find('queue-editor')
      requireOutcome(input.enabled && typeof input.onChange==='function','Editor unavailable')
      return {page,find,click,input}
    }
    return {open,store,writes,reject(){reject=true},get dialog(){return dialog}}
  }
}

export async function checkQueue(fixture, mode='save') {
  const state=fixture()
  const {page,find,click,input}=state.open()
  const next=mode==='side'?'/side fixture':'updated · 已修改'
  requireOutcome(input.value==='second','Wrong original text')
  input.onChange(next)
  requireOutcome(find('queue-editor').value===next,'Edited value not applied')
  if (mode==='offline') {
    page.offline=true
    requireOutcome(!find('保存修改').enabled,'Offline save enabled')
  } else if (mode==='discard') {
    click('放弃修改')
    requireOutcome(!page.editQueuedId,'Discard left editor open')
  } else {
    click('保存修改')
    requireOutcome(state.writes.length===0,'Wrote before confirmation')
    const accept=mode!=='cancel'
    if (mode==='conflict') state.store[1].text='changed elsewhere'
    if (mode==='reject') state.reject()
    if (state.dialog) {
      const action=accept?state.dialog.secondaryButton:state.dialog.primaryButton
      requireOutcome(action.value===(accept?'确认':'返回'),'Unexpected confirmation choice')
      action.action()
    }
    // sendThreadControl is started (not returned) by the dialog. All test I/O is local.
    await new Promise(done=>setImmediate(done))
    requireOutcome(!page.pending,'Command did not settle')
    if (mode==='side') {
      requireOutcome(page.feedback?.includes('侧聊'), 'Missing side chat feedback')
      requireOutcome(!state.writes.length && find('queue-editor').value===next,
        'SIDE_COMMAND_SENT writes='+state.writes.length)
    } else if (mode==='save') {
      const again=state.open().input.value
      requireOutcome(again===next && state.writes.length===1,
        'SAVE_NOT_PERSISTED writes='+state.writes.length+' reopened='+JSON.stringify(again))
      requireOutcome(!!state.dialog && !page.editQueuedId && page.queuedDrafts.size===0,'Missing confirmation or draft cleanup')
    } else {
      requireOutcome(!!state.dialog && find('queue-editor').value===next,'Uncommitted draft lost')
      if (mode==='reject') requireOutcome(page.feedback==='fixture refused','Missing refusal feedback')
    }
  }
  const expected=mode==='save'?next:mode==='conflict'?'changed elsewhere':'second'
  requireOutcome(state.store[0].text==='first' && state.store[1].text===expected,'Unexpected queue contents')
  requireOutcome(state.writes.length===Number(mode==='save'||mode==='reject'),'Unexpected dispatch count')
}

export const cases=['save','cancel','discard','offline','conflict','reject','side']
if (import.meta.main) {
  try {
    const fixture=await queueFixture(process.argv[3])
    for(const mode of (process.argv[4]==='--side'?['side']:cases)) {
      await checkQueue(fixture,mode)
      console.log('PASS queue',mode)
    }
  } catch(e) {
    if (!(e instanceof QueueGap)) throw e
    console.log('PARITY_DIFFERENCE queue',e.message)
    process.exitCode=1
  }
}
