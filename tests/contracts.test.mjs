import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import * as wire from '../entry/src/main/ets/Wire.ts'
import { acceptSnapshot, appendTextDelta, matchesSend, threadStreamChanged } from '../entry/src/main/ets/Recovery.ts'
import { markdownBlocks, markdownInline, markdownLink } from '../entry/src/main/ets/Markdown.ts'

const visibleBodies = {
 notification:[{title:'Notice',detail:'System detail'},'System detail'],
 user_message:[{text:'Instruction'},'Instruction'],
 assistant_message:[{text:'Published reply',phase:'final_answer'},'Published reply'],
 reasoning:[{text:'Published summary',hidden:'PRIVATE'},'Published summary'],
 proposed_plan:[{markdown:'# Plan'},'# Plan'],
 todo_list:[{steps:[{text:'First step',status:'running'}]},'First step'],
 user_input_request:[{questions:[{question:'Which format?'}]},'Which format?'],
 file_change:[{fileName:'fixture.md',operation:'edit',diffStr:'+fixture'},'fixture.md'],
 command_execution:[{input:'echo fixture',output:'fixture output',exitCode:0},'退出码 0'],
 file_search:[{results:[{fileName:'fixture.md',line:2}]},'fixture.md:2'],
 web_search:[{results:[{title:'Fixture search'}]},'Fixture search'],
 approval_request:[{prompt:'Read project file?'},'Read project file?'],
 checkpoint:[{files:[{}]},'1 个文件'],
 run_interrupt_request:[{message:'Request sent'},'Request sent'],
 run_interrupt_result:[{message:'Stopped'},'Stopped'],
 system_notice:[{message:'System notice'},'System notice'],
 error:[{failure:{message:'Fixture failed'}},'Fixture failed'],
 compaction:[{summary:'Compaction summary'},'Compaction summary'],
 handoff:[{summary:'Handoff summary'},'Handoff summary'],
 fork:[{source:{threadId:'parent'}},'parent'],
 thread_created:[{targetModel:'fixture-model'},'fixture-model'],
 secret_request:[{label:'Fixture label',secretStatus:'pending',value:'PRIVATE'},'Fixture label'],
 link_request:[{reason:'Link this environment',linkStatus:'pending'},'Link this environment'],
 feedback_request:[{preview:{conversation:'PRIVATE'},feedbackStatus:'pending'},'查看反馈预览'],
 handoff_request:[{label:'Remote environment',handoffStatus:'pending'},'Remote environment'],
 subagent:[{prompt:'Check',progress:'In progress',result:'Finished'},'Finished'],
 dynamic_tool:[{toolName:'Test tool',output:{visible:'Fixture result'}},'Fixture result']
}
function projection(type,fields = {},visibility = 'local',sourceThreadId = 'thread') {
 return {sourceThreadId,visibility,sourceItemId:'item',item:{id:'item',threadId:sourceThreadId,
  messageId:'message',type,status:'completed',...fields}}
}
for (const [type,[fields,expected]] of Object.entries(visibleBodies)) {
 test('TurnItem '+type+' keeps a user-visible field and rejects a foreign local row',()=>{
  const row = projection(type,fields)
  const view = wire.timeline({threadId:'thread',items:[row,row]},'thread')
  assert.equal(view.length,1)
  assert.equal(view[0].type,type)
  assert(view[0].text.includes(expected))
  assert(!JSON.stringify(view).includes('PRIVATE'))
  assert.deepEqual(wire.timeline({threadId:'thread',items:[projection(type,fields,'local','foreign')]},'thread'),[])
 })
}

test('assistant phases, current streaming, withheld and unknown bodies',()=>{
 for(const [phase,title] of [['commentary','进展'],['partial_answer','阶段答复'],['final_answer','最终答复']]) {
  const [line]=wire.timeline({items:[projection('assistant_message',{phase,text:'Live',streaming:phase!=='final_answer'})]},'thread')
  assert.equal(line.heading,title)
  assert.equal(line.streaming,phase!=='final_answer')
 }
 const [unknown]=wire.timeline({items:[projection('future_kind',{text:'PRIVATE',password:'PRIVATE'})]},'thread')
 assert.equal(unknown.type,'future_kind')
 assert.equal(unknown.text,'')
 const [withheld]=wire.timeline({items:[projection('assistant_message',{text:'PRIVATE',textOmitted:true})]},'thread')
 assert.equal(withheld.text,'正文暂未载入')
 const [expired]=wire.timeline({items:[projection('dynamic_tool',{output:'PRIVATE',outputExpired:true,outputOmitted:true})]},'thread')
 assert.match(expired.text,/结果已过期/)
 assert(!JSON.stringify(expired).includes('PRIVATE'))
})

const domainEvents = JSON.parse(readFileSync(new URL('./domain-events.json',import.meta.url),'utf8'))
assert.equal(new Set(domainEvents).size,50)
for (const type of domainEvents) {
 test('DomainEvent '+type+' invalidates only its current stream beyond the cursor',()=>{
  const update={kind:'event',sequence:12,event:{threadId:'thread',type}}
  assert(threadStreamChanged(update,'thread',10))
  assert(!threadStreamChanged(update,'thread',12))
  assert(!threadStreamChanged(update,'foreign',10))
  assert(!threadStreamChanged({...update,event:undefined},'thread',10))
 })
}

const statusSamples = {
 connecting:[{status:'idle'},'connecting'],
 reconnecting:[{status:'running'},'reconnecting'],
 offline:[{status:'completed'},'offline'],
 approval:[{status:'running',pendingRuntimeRequest:{kind:'command'}},'offline'],
 input:[{status:'running',pendingRuntimeRequest:{kind:'user_input'}},''],
 action:[{status:'idle',pendingBackgroundTasks:[{needsUserAction:true}]},''],
 request:[{status:'running',pendingGuestMessageCount:2},''],
 preparing:[{status:'preparing'},''],
 working:[{status:'running'},''],
 waiting:[{status:'running',blockedOnThreadWait:true},''],
 failed:[{status:'failed'},''],
 limited:[{status:'failed',lastErrorClass:'usage_limit'},''],
 ready:[{status:'completed'},'']
}
for (const [status,[thread,connection]] of Object.entries(statusSamples)) {
 test('ThreadList '+status+' respects its source state',()=>{
  assert.equal(wire.listStatus(thread,connection),status)
  if (status!=='ready') assert.notEqual(wire.listStatus({status:'completed'},''),status)
 })
}
for(const status of ['idle','preparing','queued','starting','running','waiting','completed','interrupted','failed','cancelled','rolled_back']) {
 test('Shell '+status+' has a display status',()=>assert.notEqual(wire.label({status}),'状态未知'))
}
for(const status of ['idle','pending','running','waiting','completed','failed','cancelled','interrupted']) {
 test('TurnItemStatus '+status+' has a display status',()=>assert.notEqual(wire.itemState(status),status))
}
for(const state of ['running','waiting','paused','completed','stopped','skipped','cancelled','step','wait','agent','ask','sleep','queue','failed']) {
 test('Workflow '+state+' has an explicit label',()=>assert(!wire.workflowLabel(state).startsWith('未知类型')))
}
test('workflow choice identity and required reason survive projection',()=>{
 const choices=wire.workflowChoices({request:{choices:['Review','Skip',false],
  choiceDetails:[{value:'Review',description:'Review only',requireReason:true},{value:'Other',requireReason:true}]}})
 assert.deepEqual(choices.map(x=>[x.value,x.requireReason]),[['Review',true],['Skip',false]])
 assert.deepEqual(wire.workflowChoices({request:{choices:'Free text'}}),[])
})

test('outbox acknowledgement only matches the same authorized local message',()=>{
 const send={workspaceKey:'workspace',threadId:'thread',commandId:'command',messageId:'message'}
 for (const [workspace,thread,id,own] of [
  ['foreign','thread','message',true],['workspace','foreign','message',true],
  ['workspace','thread','different',true],['workspace','thread','message',false]
 ]) assert(!matchesSend(send,workspace,thread,id,own))
 assert(matchesSend(send,'workspace','thread','message',true))
 const inherited=projection('user_message',{text:'inherited'},'inherited','foreign')
 const record={projection:{thread:{id:'thread'},visibleTurnItems:[inherited],messages:[
  {id:'message',role:'assistant',threadId:'thread'},{id:'message',role:'user',threadId:'foreign'},
  {id:'queued',role:'user',threadId:'thread'}
 ]}}
 assert.deepEqual(wire.localUserMessages(record,'thread',wire.timeline(record,'thread')),['queued'])
})
test('queue wraps the same command and only exposes queued rows in the selected thread',()=>{
 const sent=wire.queueText('thread','command','message','queue me')
 assert.equal(sent.explicitQueue,true)
 assert.equal(sent.deliveryIntent,undefined)
 assert.deepEqual(sent.dispatchMode,{type:'queue_after_active'})
 const history={projection:{thread:{id:'thread'},visibleTurnItems:[],messages:[
  {id:'message',role:'user',threadId:'thread',text:'queue me'}],runs:[
  {id:'run',threadId:'thread',userMessageId:'message',status:'queued',queuePosition:1},
  {id:'foreign',threadId:'foreign',userMessageId:'message',status:'queued'},
  {id:'active',threadId:'thread',userMessageId:'message',status:'running'}
 ]}}
 assert.deepEqual(wire.queuedRuns(history,'thread'),[{id:'run',position:1,text:'queue me',held:false}])
 assert.deepEqual(wire.queuedRuns(history,'foreign'),[])
})
test('snapshot migration and replay allow progress without regressing the same log',()=>{
 const a={eventLogId:'a',snapshotSequence:5}
 assert(acceptSnapshot(undefined,{}))
 assert(acceptSnapshot({},a))
 assert(!acceptSnapshot(undefined,{eventLogId:'a',snapshotSequence:-1}))
 assert(!acceptSnapshot(a,{}))
 assert(!acceptSnapshot(a,{eventLogId:'a',snapshotSequence:4}))
 assert(acceptSnapshot(a,{eventLogId:'a',snapshotSequence:7}))
 assert(acceptSnapshot(a,{eventLogId:'b',snapshotSequence:0}))
})
test('text chunks append, replay safely, and force a fresh snapshot for gaps or conflicts',()=>{
 const text='A😀'
 assert.equal(appendTextDelta(text,{offset:3,chunk:'B'}),'A😀B')
 assert.equal(appendTextDelta('A😀B',{offset:1,chunk:'😀B'}),'A😀B')
 assert.equal(appendTextDelta('A😀B',{offset:3,chunk:'BC'}),'A😀BC')
 for(const change of [{offset:7,chunk:'B'},{offset:2,chunk:'bad'},{offset:-1,chunk:'B'},{offset:2.5,chunk:'B'}]) {
  assert.equal(appendTextDelta(text,change),undefined)
 }
})
test('Markdown streaming structure, complete spans, copyable code, checked lists and tables',()=>{
 const open='# Title\n> Note\n  - [x] Task\n| A | B |\n| --- | --- |\n| one | two |\n~~~ts\nconst text=1'
 const parsed=markdownBlocks(open)
 assert.deepEqual(parsed.map(x=>x.kind),['heading','quote','list','table','table','code'])
 assert.deepEqual(parsed[4].cells,['one','two'])
 assert.equal(parsed[5].text,'const text=1')
 assert.equal(parsed[5].language,'ts')
 const final=markdownBlocks(open+'\n~~~\n**Done**')
 assert.deepEqual(final.slice(0,parsed.length),parsed)
 assert.equal(markdownInline(final.at(-1).text)[0].kind,'strong')
 assert.deepEqual(markdownInline('**still').map(x=>x.kind),['text'])
 assert.deepEqual(markdownInline('_emphasis_ `code` ~~strike~~').filter(x=>x.kind!=='text').map(x=>x.kind),
  ['emphasis','code','strike'])
})
test('links and secret references cannot inject or accept unsupported destinations',()=>{
 assert(markdownLink('https://example.org/notes'))
 for(const link of ['javascript:alert','data:text/plain,test','file:///sandbox','https://name@host.test/a','https://host.test\\bad']) {
  assert(!markdownLink(link))
  assert(markdownInline('[label]('+link+')').every(x=>x.kind==='text'))
 }
 const file='/synthetic/secrets/files/'+'a'.repeat(32)
 assert.match(wire.secretReference('FIXTURE_KEY',file),/^FIXTURE_KEY \(saved in /)
 assert.throws(()=>wire.secretReference('FIXTURE_KEY','/tmp/bad'))
 assert.throws(()=>wire.secretReference('BAD NAME',file))
})
