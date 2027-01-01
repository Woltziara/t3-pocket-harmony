import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import * as wire from '../entry/src/main/ets/Wire.ts'
import { offlineMatches, acceptSnapshot, appendTextDelta, matchesSend, threadStreamChanged } from '../entry/src/main/ets/Recovery.ts'
import { spokenText, markdownBlocks, markdownInline, markdownLink, studioThreadId, displayBlocks } from '../entry/src/main/ets/Markdown.ts'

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

test('the composer shows selected effort and speed without a default badge',()=>{
 const model = {instanceId:'codex',model:'gpt-6.2-sol'}
 const effort = {id:'reasoningEffort',value:'high'}
 assert.deepEqual(wire.modelCaption(model),{name:'GPT-6.2 Sol',effort:'',speed:0})
 for (const [value,speed] of [['default',0],['priority',1],['ultrafast',2]]) {
  assert.deepEqual(wire.modelCaption({...model,options:[effort,{id:'serviceTier',value}]}),
   {name:'GPT-6.2 Sol',effort:'高',speed})
 }
 assert.deepEqual(wire.modelCaption({...model,options:[{id:'reasoningEffort',value:'xhigh'}]}),
  {name:'GPT-6.2 Sol',effort:'极高',speed:0})
})

test('completed work folds across child task cards while replies, approvals and the child stay visible',()=>{
 const items=[
  projection('assistant_message',{id:'one',phase:'commentary',text:'Visible progress'}),
  projection('command_execution',{id:'two',input:'node test'}),
  projection('subagent',{id:'three',driver:'antigravity',title:'Child',status:'running',prompt:'Task'}),
  projection('dynamic_tool',{id:'four',toolName:'browser'}),
  projection('approval_request',{id:'five',prompt:'Approve?',status:'pending'}),
  projection('assistant_message',{id:'six',phase:'final_answer',text:'Visible result'}),
  projection('checkpoint',{id:'seven',files:[]})
 ].map(row=>({...row,sourceItemId:row.item.id,item:{...row.item,runId:'r1'}}))
 const rows=wire.groupActivity(wire.timeline({items},'thread'))
 assert.deepEqual(rows.map(row=>row.type),['assistant_message','activity','subagent','approval_request','assistant_message'])
 assert.equal(rows[1].activity.length,2)
 assert.equal(rows[2].icon,'antigravity')
 assert.equal(rows[4].text,'Visible result')
 assert.equal(wire.providerIcon('gpt-6.2-sol'),'codex')
 assert.equal(wire.providerIcon('gemini-4-neon'),'antigravity')
})

test('subagent prompts stay out of the parent transcript and file changes stay in the work log',()=>{
 const task = projection('subagent',{id:'a',title:'Child task',childThreadId:'child',prompt:'private assignment',
  status:'running',startedAt:'2026-12-28T07:17:05Z'})
 const file = projection('file_change',{id:'b',fileName:'/Users/test/project/EnterpriseWorkspace.tsx'})
 const edit = projection('file_change',{id:'c',changes:[{path:'/Users/test/project/Other.tsx',operation:'edit'}],diffStr:'change'})
 const reply = projection('assistant_message',{id:'d',text:'**Result**'})
 const rows=wire.groupActivity(wire.timeline({items:[task,file,edit,reply].map(row=>({...row,sourceItemId:row.item.id}))},'thread'))
 assert.deepEqual(rows.map(row=>row.type),['subagent','activity','assistant_message'])
 assert.equal(rows[0].targetThreadId,'child')
 assert.equal(rows[0].toolLabel,'Child task')
 assert(!JSON.stringify(rows).includes('private assignment'))
 assert.equal(wire.elapsedLabel(rows[0].startedAt,'',Date.parse('2026-12-28T07:29:43Z')),'12 分 38 秒')
 assert.equal(wire.activityLabel(rows[1].activity),'2 次文件变更')
 assert.equal(wire.activityLabel([rows[1].activity[0]]),'修改 EnterpriseWorkspace.tsx · 完成')
 assert.equal(rows[1].activity[1].diff,'change')
 assert.equal(rows[2].text,'**Result**')
})

test('streaming summaries replace the preview but preserve the original history and run boundaries',()=>{
 const items = [
  projection('reasoning',{id:'a',runId:'first',text:'First\n\nSecond'}),
  projection('command_execution',{id:'b',runId:'first',input:'node test'}),
  projection('reasoning',{id:'c',runId:'first',text:'Third\n\nFourth',streaming:true}),
  projection('reasoning',{id:'d',runId:'next',text:'Another run'})
 ].map(row=>({...row,sourceItemId:row.item.id}))
 const rows=wire.timeline({items},'thread')
 const display=wire.groupActivity(rows)
 assert.equal(display.length,2)
 assert.equal(wire.latestSummary(display[0].activity),'Fourth')
 assert.deepEqual(display[0].activity,rows.slice(0,3))
 const updated=wire.updateTimelineText(rows[2],rows[2].text+'\n\nFifth',true)
 assert.equal(wire.latestSummary(wire.groupActivity([rows[0],rows[1],updated])[0].activity),'Fifth')
 assert.equal(wire.latestSummary(display[1].activity),'Another run')
})

test('tool output stays literal and collapsed without hiding replies, attachments or approvals',()=>{
 const input = '/bin/zsh -lc \'set -eu\nLANG=en_US.UTF-8 NODE_ENV=test\nexit 0\''
 const items = [
  projection('assistant_message',{id:'a',text:'进展说明'}),
  projection('command_execution',{id:'b',input,output:'*literal*',exitCode:0}),
  projection('dynamic_tool',{id:'c',toolName:'browser',output:'raw result'}),
  projection('approval_request',{id:'d',prompt:'Allow?',status:'pending'}),
  projection('command_execution',{id:'e',input:'false',exitCode:1}),
  projection('assistant_message',{id:'f',text:'**结果**',attachments:[{id:'image',type:'image'}]})
 ].map(row=>({...row,sourceItemId:row.item.id}))
 const rows = wire.timeline({items},'thread')
 const view = wire.groupActivity(rows)
 assert.deepEqual(view.map(row=>row.type),['assistant_message','activity','approval_request','activity','assistant_message'])
 assert.equal(wire.activityLabel(view[1].activity),'1 次浏览器操作 · 1 条命令')
 assert.equal(view[1].activity[0].text,input+'\n*literal*\n退出码 0')
 assert.equal(wire.activityLabel(view[3].activity),'运行 false · 失败 · 退出码 1')
 assert.deepEqual(view.flatMap(row=>row.activity ?? [row]),rows)
})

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
test('table rows share column weights and the longer explanation gets more room',()=>{
 const blocks=displayBlocks('标题\n| 问题 | 实际原因 |\n| --- | --- |\n| 一 | 这是一段需要占用更大宽度的原因说明 |\n| 二 | 短 |\n结论')
 assert.deepEqual(blocks.map(group=>group.length),[1,3,1])
 const table=blocks[1]
 assert(table[0].columnWeights[1]>table[0].columnWeights[0])
 for (const row of table) assert.deepEqual(row.columnWeights,table[0].columnWeights)
})

test('message formatting preserves headings, inline code and references in the same block sequence',()=>{
 const source = '**Heading**\n\n[File](/Users/example/work.md)\n\n' + String.fromCharCode(96) + 'NODE_ENV' + String.fromCharCode(96)
 const groups = displayBlocks(source)
 assert.deepEqual(groups.map(group=>markdownInline(group[0].text)[0].kind),['strong','path','code'])
})

test('Studio references keep the readable label and only resolve threads from this environment',()=>{
 const url = 't3-thread://v2/env-1/thread:delegated-task:command%3Amcp'
 const path = '/Users/example/Project Files/output.md'
 const spans = markdownInline('[会话]('+url+') · [文件]('+path+')')
 assert.deepEqual(spans.map(x=>x.text),['会话',' · ','文件'])
 assert.deepEqual(spans.map(x=>x.kind),['thread','text','path'])
 assert.equal(studioThreadId(url,'env-1'),'thread:delegated-task:command:mcp')
 assert.equal(studioThreadId(url,'env-2'),'')
 assert.equal(studioThreadId(url+'%2Fother','env-1'),'')
 assert.equal(studioThreadId(url+'%','env-1'),'')
 assert.equal(markdownInline('LANG=en_US.UTF-8 NODE_ENV=test').map(x=>x.text).join(''),'LANG=en_US.UTF-8 NODE_ENV=test')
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


test('switching models keeps supported controls and never redirects an active Steer',()=>{
 const current = {instanceId:'codex', model:'gpt-6.3-astra', options:[{id:'reasoningEffort',value:'high'}]}
 const control = {id:'serviceTier',type:'select',label:'Speed',options:[{id:'priority',label:'Fast'}]}
 const catalog = [{instanceId:'codex',models:[{slug:current.model,capabilities:{optionDescriptors:[control]}}]}]
 assert.deepEqual(wire.modelControls(catalog,current),[control])
 const fast = wire.selectModelOption(current,control.id,'priority')
 assert.equal(wire.modelCaption(fast).speed,1)
 assert.deepEqual(wire.selectModelOption(fast,control.id),current)
 const next = {instanceId:'other',model:'next'}
 assert.equal(wire.modelForSend(current,next,true),undefined)
 assert.deepEqual(wire.modelForSend(current,next,false),next)
 assert.deepEqual(wire.modelForSend(fast,undefined,false),fast)
})

test('an active session decides whether a provider can hand off the conversation',()=>{
 const thread = {id:'a',activeRunId:'r',activeProviderThreadId:'p'}
 const session = {id:'s',status:'running',capabilities:{sessions:{supportsProviderSwitchingViaHandoff:true}}}
 const projection = {thread,providerThreads:[{id:'p',appThreadId:'a',providerSessionId:'s'}],providerSessions:[session]}
 assert.equal(wire.allowsProviderSwitch({projection},'a'),true)
 assert.equal(wire.allowsProviderSwitch({projection},'b'),false)
 session.capabilities.sessions.supportsProviderSwitchingViaHandoff = false
 assert.equal(wire.allowsProviderSwitch({projection},'a'),false)
})

test('side chats fork the stable parent and stay out of the main list',()=>{
 const parent = {id:'main',projectId:'p',title:'Main',latestRunId:'r',status:'running'}
 const side = {...parent,id:'side',lineage:{sideChat:true,parentThreadId:'main'}}
 const child = {...parent,id:'job',lineage:{relationshipToParent:'subagent',parentThreadId:'main'}}
 const threads = [side,child,parent,{...side,id:'archived',archivedAt:'now'}]
 assert.deepEqual(wire.sideChats(threads,'main'),[side])
 assert.deepEqual(wire.visible({projects:[{id:'p',title:'P'}],threads},'',''),[parent])
 assert.equal(wire.canStartSideChat(parent),true)
 assert.equal(wire.canStartSideChat(side),false)
 assert.equal(wire.canStartSideChat(child),false)
 const fork = JSON.parse(wire.frame(wire.sideChatFork('main','side','cmd'))).payload
 assert.deepEqual(fork,{type:'thread.fork',sourceThreadId:'main',targetThreadId:'side',commandId:'cmd',
  title:'Side Chat',sideChat:true,sourcePoint:{type:'latest_stable'},createdBy:'user',creationSource:'mobile'})
})

test('wide layouts reserve room for the active chat when both panels are visible',()=>{
 for (let width=940;width<=1600;width+=10) {
  for (const desired of [220,324,460]) {
   const [left,right] = wire.paneWidths(width,desired,true,true)
   assert.ok(left>=220 && right>=300 && width-left-right-10>=380)
  }
 }
})


test('side chat preview keeps the conversation readable across successive tool updates',()=>{
 const question = projection('user_message',{id:'question',text:'Question'})
 const tools = Array.from({length:30},(_,i)=>projection('dynamic_tool',{id:'tool-'+i,toolName:'lookup'}))
 const answer = projection('assistant_message',{id:'answer',text:'Answer'})
 const items = [question,...tools,answer].map(row=>({...row,sourceItemId:row.item.id}))
 const lines = wire.timeline({items},'thread')
 assert.deepEqual(wire.previewMessages(lines).map(row=>row.text),['Question','Answer'])
 assert.deepEqual(wire.previewMessages(wire.groupActivity(lines)).map(row=>row.text),['Question','Answer'])
 assert.equal(wire.groupActivity(lines)[1].activity.length,30)
})

test('collapsing the sidebar only changes the available space for the conversation',()=>{
 const [left,right] = wire.paneWidths(1105,324,true,true)
 const [closed,preview] = wire.paneWidths(1105,324,false,true)
 assert.equal(left,324)
 assert.equal(closed,0)
 assert.ok(preview>=right && preview<=410)
 assert.ok(1105-preview>1105-left-right)
})


test('offline replay only uses the original studio, thread, project and permission settings',()=>{
 const thread = {id:'t',projectId:'project',runtimeMode:'approval-required',interactionMode:'plan'}
 const row = {workspaceKey:'device',environmentId:'studio',projectId:'project',
  runtimeMode:'approval-required',interactionMode:'plan',command:wire.queueText('t','cmd','msg','offline')}
 assert.ok(offlineMatches(row,'device','studio',thread))
 assert.equal(offlineMatches(row,'device','other',thread),false)
 for (const change of [{id:'other'},{projectId:'other'},{runtimeMode:'full-access'},{interactionMode:'default'},
  {deletedAt:'now'},{archivedAt:'now'},{pendingRuntimeRequest:{id:'prompt'}}]) {
  assert.equal(offlineMatches(row,'device','studio',{...thread,...change}),false)
 }
})

test('a branch points to the completed response, not the latest run or an inherited turn',()=>{
 const local=projection('assistant_message',{id:'a',text:'reply',runId:'r'})
 const inherited=projection('assistant_message',{id:'b',text:'earlier',runId:'r'},'inherited','other')
 const history={projection:{thread:{id:'thread'},runs:[{threadId:'thread',id:'r',status:'completed'}],
  visibleTurnItems:[local,inherited]}}
 const [answer,earlier]=wire.timeline(history,'thread')
 assert.ok(answer.forkable)
 assert.equal(earlier.forkable,false)
 const fork=JSON.parse(wire.frame(wire.forkAtRun('thread','child','cmd',answer.runId,'Branch'))).payload
 assert.deepEqual(fork.sourcePoint,{type:'run',runId:'r'})
 assert.equal(fork.sideChat,undefined)
 history.projection.runs[0].status='running'
 assert.equal(wire.timeline(history,'thread')[0].forkable,false)
})

test('read-aloud uses the displayed text of a reply, including links and table cells',()=>{
 const result=spokenText('**Title** [link](https://example.org)\n\n|A|B|\n|---|---|\n|1|2|')
 assert.ok(result.includes('Title link'))
 assert.ok(result.includes('1，2'))
 assert.ok(!result.includes('https://example.org') && !result.includes('**'))
})


test('composer holds one row until the draft exceeds the compact slot',()=>{
 const compact=wire.composerLayout(318,0,22,false)
 assert.deepEqual(compact,[0,142,44,44])
 assert.deepEqual(wire.composerLayout(318,134,22,false),compact)
 assert.equal(wire.composerLayout(318,135,22,false)[0],1)
 assert.equal(wire.composerLayout(318,20,44,true)[0],1)
 assert.equal(wire.composerLayout(318,500,440,true)[2],100)
 assert.equal(wire.composerLayout(760,135,22,false)[0],0)
 assert.deepEqual(wire.composerLayout(318,0,22,false,true),[0,108,44,44])
 assert.equal(wire.composerLayout(318,115,22,false,true)[0],1)
})

test('only the current steerable provider turn offers immediate steering',()=>{
 const thread={id:'t',activeRunId:'r',activeProviderThreadId:'p'}
 const run={id:'r',threadId:'t',status:'running',activeAttemptId:'a'}
 const turns={supportsActiveSteering:true}
 const history={projection:{thread,runs:[run],providerThreads:[{id:'p',appThreadId:'t',providerSessionId:'s'}],
   providerSessions:[{id:'s',status:'running',capabilities:{turns}}],
   providerTurns:[{status:'running',runAttemptId:'a'}]}}
 assert.equal(wire.steerableRun(history,'t'),'r')
 assert.equal(wire.steerableRun(history,'other'),'')
 delete thread.activeRunId
 assert.equal(wire.steerableRun(history,'t'),'r')
 run.activeAttemptId='old'
 assert.equal(wire.steerableRun(history,'t'),'')
 run.activeAttemptId='a'
 turns.supportsActiveSteering=false
 assert.equal(wire.steerableRun(history,'t'),'')
 thread.latestRunStopRequested=true
 turns.supportsActiveSteering=true
 assert.equal(wire.steerableRun(history,'t'),'')
})

test('Android compact, floating, split and file inspector thresholds use the entire viewport', () => {
  for (const [width,height,mode] of [[351,776,'phone'],[599,800,'phone'],[600,600,'drawer'],
    [719,800,'drawer'],[720,600,'split'],[1107,599,'phone'],[1107,776,'split'],[351,776,'phone']]) {
    assert.equal(wire.workspaceLayout(width,height),mode)
    assert.equal(wire.workspaceWidth(width,mode!=='phone'),mode==='phone' ? width : width-72)
  }
  assert.deepEqual([600,719,720,1107,1400].map(wire.androidSidebarWidth),[280,280,280,354,380])
  assert.deepEqual([819,820,1107].map(w=>wire.androidInspectorWidth(w,true)),[0,328,443])
  assert.equal(wire.androidInspectorWidth(1400,false),0)
  assert.equal(wire.sidebarBesideInspector(1107,354,443),false)
  assert.equal(wire.sidebarBesideInspector(1120,352,448),true)
})

const grouped = (id,group,fields = {}) => ({id,projectId:'p',createdAt:'2026-12-01T00:00:00Z',
  updatedAt:'2026-12-10T00:00:00Z',group:group ? {id:group,name:'same'} : null,...fields})

test('Android uses group IDs across projects, never coalesces names or unrelated threads', () => {
  const rows = [grouped('a','x'),grouped('b','y'),grouped('c','x',{projectId:'p2'}),grouped('d'),grouped('e')]
  const groups = wire.threadShelves(rows,[],0)
  assert.deepEqual(groups.map(g=>g.items.map(t=>t.id)),[['a','c'],['b'],['d'],['e']])
  assert.deepEqual(groups.map(g=>g.name),['same','same','',''])
  assert.deepEqual(wire.threadShelves([],[],0),[])
})

test('a pin lifts active siblings, while snoozed and settled have independent group keys', () => {
  const rows = [grouped('a','x',{pinnedAt:'2026-12-02'}),grouped('b','x',{activeRunId:'running'}),
    grouped('c','x',{snoozedUntil:'2027-01-01'}),grouped('d','x',{settledOverride:'settled'})]
  const groups = wire.threadShelves(rows,[],Date.parse('2026-12-31'))
  assert.deepEqual(groups.map(g=>[g.key,g.items.length,g.collapsed]),[['x',2,false],['snoozed:x',1,true],['settled:x',1,true]])
  assert.deepEqual(wire.threadShelves(rows,['x','settled:x'],0).map(g=>g.collapsed),[true,true,false])
  assert.deepEqual(wire.nextGroupToggles(['x'],'x'),[])
})

test('later runs do not reorder a group, while approvals wake snoozed threads', () => {
  const rows = [grouped('a','a',{createdAt:'2026-01-01',updatedAt:'2026-12-31'}),
    grouped('b','b',{createdAt:'2026-02-01'}),grouped('c','a',{createdAt:'2026-03-01'}),
    grouped('d',null,{snoozedUntil:'2027-01-01',hasPendingApprovals:true})]
  assert.deepEqual(wire.threadShelves(rows,[],0).map(g=>g.items.map(t=>t.id)),[['b'],['a','c'],['d']])
  assert.ok(wire.activeOrderKeyAt(1)<wire.activeOrderKeyAt(0))
})

test('read errors distinguish a refused scope from invalid usage dates and omit Studio details', () => {
  const failure = error => ({exit:{_tag:'Failure',cause:[{_tag:'Fail',error}]}})
  for (const [scope,expected] of [['diagnostics:read','usageDenied'],['filesystem:read','filesDenied']]) {
    const status = wire.readFailure(failure({_tag:'EnvironmentAuthorizationError',requiredScope:scope,message:'private'}))
    assert.equal(status,expected)
    assert.ok(wire.readFailureText(status).includes(scope))
    assert.ok(!wire.readFailureText(status).includes('private'))
  }
  assert.equal(wire.readFailure(failure({_tag:'UsageReadError',reason:'invalidWindow'})), 'window')
  assert.equal(wire.readFailure(failure({_tag:'UsageReadError',reason:'scanFailed'})), 'scan')
  assert.equal(wire.readFailure(failure({_tag:'Other',message:'private'})), 'rejected')
})

test('current Studio reports the specific read permission alongside the legacy scope', () => {
  const failure = {exit:{_tag:'Failure', cause:[{_tag:'Fail', error:{
    _tag:'EnvironmentAuthorizationError', requiredScope:'orchestration:read',requiredPermission:'diagnostics:read'
  }}]}}
  assert.equal(wire.readFailure(failure),'usageDenied')
  failure.exit.cause[0].error.requiredPermission = 'filesystem:read'
  assert.equal(wire.readFailure(failure),'filesDenied')
})

test('Studio quota windows remain readable independently of history permissions', () => {
  const provider = {instanceId:'demo',usageLimits:{checkedAt:'2026-12-31T00:00:00Z',
    windows:[{label:'5h',usedPercent:80},{label:'week',usedPercent:0},{label:'unavailable',usedPercent:-1}]}}
  assert.deepEqual(wire.providerLimitRows([provider]).map(row=>row.remaining),[20,100])
  assert.deepEqual(wire.providerLimitRows([{...provider,enabled:false}]),[])
  assert.deepEqual(wire.providerLimitRows([{instanceId:'none'}]),[])
})

test('only user bodies tall enough to double the folded height can fold; timestamps follow the message role', () => {
  assert.equal(wire.canFoldBody(351.99),false)
  assert.equal(wire.canFoldBody(352),true)
  assert.equal(wire.canFoldBody(NaN),false)
  const event = {createdAt:'2026-12-31T08:00:00',updatedAt:'2026-12-31T09:12:00'}
  assert.equal(wire.messageTime({...event,type:'user_message'}),'08:00')
  assert.equal(wire.messageTime({...event,type:'assistant_message'}),'09:12')
  assert.equal(wire.messageTime({type:'assistant_message'}),'')
})

test('usage exposes native providers and live HTTP accounts without changing the snapshot',()=>{
  const windows=[{id:'day',label:'Daily',usedPercent:38}]
  const provider={instanceId:'local',driver:'codex',auth:{label:'Pro'},usageLimits:{checkedAt:'2026-01-01',windows}}
  const native=wire.nativeLimitAccounts([provider,{...provider,installed:false},{...provider,enabled:false}])
  assert.equal(native.length,1)
  assert.equal(native[0].plan,'Pro')
  const source={id:'hub',kind:'http',label:'Quota',checkedAt:'2026-01-02',accounts:[],
    quotaAccounts:[{id:'test',label:'Test',windows}]}
  const merged=wire.mergeLimitAccounts(source)
  assert.equal(source.accounts.length,0)
  assert.equal(merged.accounts.length,1)
  assert.equal(merged.accounts[0].driver,'Test')
  assert.equal(wire.providerLimitRows(merged.accounts)[0].remaining,62)
  assert.deepEqual(wire.mergeLimitAccounts({...source,quotaAccounts:[]}).accounts,[])
})
