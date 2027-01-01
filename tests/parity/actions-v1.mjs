import { file } from './paths.mjs'
// Node 26, no packages. Run with the archived snapshots unchanged. Exit 1 on a parity gap.
import {stripTypeScriptTypes as strip} from 'node:module'
import {readFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
const {visible,sendText,threadShelves,rank}=await import(file('candidate/entry/src/main/ets/Wire.ts'))
const {queuedEditDraftKey}=await import(file('android/apps/mobile/src/state/queued-edit-draft-key.ts'))
const source = path => readFileSync(file(path),'utf8')
const lines = (s,...ranges) => ranges.map(([a,b])=>s.split('\n').slice(a-1,b).join('\n')).join('\n')
const load = (src, names, context={}) => Function(...Object.keys(context), strip(src.replaceAll('export ',''))+'\nreturn {'+names+'}')(...Object.values(context))
const ets = 'candidate/entry/src/main/ets/'
const index = source(ets+'pages/Index.ets')
for(const path of [ets+'pages/Index.ets',ets+'Wire.ts']) console.log(path,createHash('sha256').update(source(path)).digest('hex'))
const shared = 'android/packages/shared/src/'
const client = 'android/packages/client-runtime/src/'
const palette = source(shared+'paletteSearch.ts')
const {messageMatcher} = load(lines(palette,[7]), 'messageMatcher', {WORKTREE_BRANCH_PREFIX:'t3',graphemeCutIndex:()=>{throw Error('unexpected truncation')}})
const queue = source(client+'queuedRunEdit.ts')
const {makeQueuedRunEditStore, queuedRunEditBlockedReason}=load(lines(queue,[49,98],[133,267]),'makeQueuedRunEditStore,queuedRunEditBlockedReason',{Atom:{make:value=>({value,pipe(){return this}}),withLabel:()=>{}},msg:x=>x,mSource:x=>x})
const {enterThreadSelection,toggleThreadSelection}=load(lines(source(client+'state/threadSelection.ts'),[15,33],[62,71]),'enterThreadSelection,toggleThreadSelection')
const {createAssistantTextSelector,serializeAssistantCitation}=load(lines(source(shared+'assistantCitations.ts'),[11,12],[27,32],[43,56],[113,115],[231,269]),'createAssistantTextSelector,serializeAssistantCitation',{ASSISTANT_CITATION_CONTEXT_LENGTH:32})
const text = 'Use saffron only once'
const shell = {projects:[{id:'p',title:'Project'}],threads:['A','B'].map(id=>({id,projectId:'p',status:'completed',title:id==='A'?'Morning':'Evening',updatedAt:'2026-01-01T00:00:00Z',latestVisibleMessage:{text:id==='A'?'all done':'bye'}}))}
function method(name){
  const start=index.indexOf('\n  '+name+'(')
  assert(start>=0, 'Review '+name)
  const body=index.slice(start+1).match(/^  .+?\{[^\n]*\}$|^  .+?\{[^\n]*\n[\s\S]*?^  \}$/m)
  assert(body && body.index===0,name)
  return body[0]
}
const methods=['rows','thread','open','resetRuntime','editQueue','insert','draftKey','readDraft','saveDraft'].map(method).join('\n')
const quote=index.match(/MenuItem\(\{content:'引用到草稿'\}[^\n]*\n\s*\.onClick\(\(\) => \{([\s\S]*?)\n        \}\)/)
assert(quote,'Review citation action')
assert.match(index,/ForEach\(threadShelves\(this.rows\(\),this.toggledGroups,Date.now\(\)\)/)
const makeHarmony=()=>{
  const {Page}=load('class Page {\n'+methods+'\nquote(m){\n'+quote[1]+'\n}}','Page',{visible,rank})
  const noop=()=>{}
  return Object.assign(new Page(),shell,{current:'A',session:{workspaceKey:'studio'},draft:'ordinary',drafts:new Map(),photos:new Map(),listScope:0,filterId:'',search:'',readNextModel:noop,stopSpeech:noop,closeEditor:noop,pendingSend:noop,readOutbox:()=>[],showAttachment:noop,measureDraft:noop,sync:noop,focusEditor:noop})
}
let failures=0
function check(id,actual,expected){
  const ok=JSON.stringify(actual)===JSON.stringify(expected)
  console.log(ok?'PASS':'GAP',id,JSON.stringify({actual,expected}))
  if(!ok)failures++
}
const mobile='android/apps/mobile/src/'
let select=enterThreadSelection('studio:A')
const {rowPress}=load(lines(source(mobile+'features/threads/thread-list-items.tsx'),[2630,2648]),'rowPress',{
  primaryAction:{},selectionMode:true,thread:'studio:B',onSelectThread:()=>assert.fail(),
  onToggleMultiSelect:key=>select=toggleThreadSelection(select,key)
})
rowPress(()=>{}).onPress({})
assert.deepEqual([...select.selectedKeys],['studio:A','studio:B'])
const {threadSearchMatchKey}=load(lines(source(client+'state/threadSearch.ts'),[289,293]),'threadSearchMatchKey')
const {scopedThreadKey}=load(lines(source(mobile+'lib/scopedEntities.ts'),[7,9]),'scopedThreadKey')
const thread={id:'A',environmentId:'studio'}
const k=threadSearchMatchKey({threadId:'A',environmentId:'studio'})
const route=[]
const {selectThread}=load(lines(source(mobile+'features/home/HomeScreen.tsx'),[588,597]),'selectThread',{
  threadSearchMatchKey,scopedThreadKey,contentOnlyThreadKeys:new Set([k]),threadSearchMatchByKey:new Map([[k,{messageId:'m1'}]]),
  requestThreadMessageJump:(key,id)=>route.push([key,id]),onSelectThread:({id})=>route.push(id)
})
selectThread(thread)
assert.deepEqual(route,[['studio:A','m1'],'A'])
console.log('Android handler controls',JSON.stringify({multiSelect:[...select.selectedKeys],route}))
const h=makeHarmony()
const q1={id:'q1',text:'first'}, q2={id:'q2',text:'second'}
const registry={get:a=>a.value,set:(a,v)=>a.value=v,subscribe:()=>()=>{}}
const store=makeQueuedRunEditStore({registry,label:'fixture'})
store.begin('studio:A',{runId:q1.id},{runs:{value:[q1,q2].map(({id})=>({id,status:'queued'}))},onRunLeftQueue:()=>assert.fail()})
assert.ok(queuedRunEditBlockedReason({otherEditOpen:!!store.get('studio:A'),openQuestionCount:0}))
const draftStore=new Map([[queuedEditDraftKey('studio:A',q1.id),'unsaved']])
assert.equal(store.get('studio:B'),null)
const edit=store.get('studio:A')
const expected=[edit.runId,draftStore.get(queuedEditDraftKey('studio:A',edit.runId))]
h.editQueue(q1)
h.editQueuedText='unsaved'
h.open('B')
check('S1 B empty',[h.current,h.draft],['B',''])
h.saveDraft('different')
h.open('A')
check('S1 A restored',[h.current,h.draft],['A','ordinary'])
check('M1 queue A→B→A',[h.editQueuedId,h.editQueuedText],expected)
h.editQueue(q1)
h.editQueuedText='unsaved'
h.editQueue(q2)
check('M1 queue q1→q2',[h.editQueuedId,h.editQueuedText],expected)
h.search='Morning'
check('S1 title search',h.rows().map(t=>t.id),['A'])
for(const query of ['saffron','done','missing']){
  const match=messageMatcher(query)
  const hits=[text,shell.threads[0].latestVisibleMessage.text].some(t=>match(t)!==null)
  assert.equal(hits,query!=='missing')
  h.search=query
  check('S1 message search '+query,h.rows().map(t=>t.id),hits?['A']:[])
}
const selector=createAssistantTextSelector(text,4,11)
assert.equal(selector.text,'saffron')
const citation=serializeAssistantCitation({version:1,environmentId:'studio',threadId:'A',messageId:'m1',...selector})
h.saveDraft('')
h.quote({text,messageId:'m1',originThread:'A',type:'assistant_message'})
const sent=sendText('A','c','m2',h.draft)
check('M2 quote only selected text with source',sent.text.trim(),citation)
const priority=makeHarmony()
priority.threads=shell.threads.map((t,i)=>({...t,status:i?'completed':'running',activeRunId:i?null:'runA',
  createdAt:i?'2026-01-03T00:00:00Z':'2026-01-01T00:00:00Z',
  updatedAt:i?'2026-01-03T00:00:00Z':'2026-01-04T00:00:00Z'}))
const panel=()=>threadShelves(priority.rows(),[],Date.parse('2026-01-05T00:00:00Z')).flatMap(b=>b.items.map(t=>t.id))
check('Custom running first before shelves',priority.rows().map(t=>t.id),['A','B'])
check('Custom running first in rendered list order',panel(),['A','B'])
priority.listScope=2
check('Custom only running filter',panel(),['A'])
const control=makeHarmony()
control.open('B')
control.open('A')
const retained=page=>JSON.stringify([page.current,page.draft])===JSON.stringify(['A','ordinary'])
assert.ok(retained(control))
control.draft='stale value injected'
assert.ok(!retained(control))
const same=(actual,expected)=>JSON.stringify(actual)===JSON.stringify(expected)
assert.ok(same(['A','B'],['A','B'])&&!same(['B','A'],['A','B']))
assert.ok(same(expected,['q1','unsaved'])&&!same(['q1','first'],expected))
assert.ok(same(citation,citation)&&!same('saffron',citation))
console.log('Mutation control: rejected injected stale ordinary draft. Natural gaps:',failures)
process.exitCode=failures?1:0

if(process.exitCode===1)console.log('PARITY_DIFFERENCE')
