// Synthetic fixtures only. Run with Bun, on loopback via HDC reverse forwarding.
const now=()=>new Date().toISOString()
const eventLogId='fixture-log'
const environmentId='fixture-studio'
let sequence=1
const watchers=new Set<{send:(frame:string)=>void}>()
const run={runId:'sample-workflow',workflow:'Review fixture',title:'Review fixture run',status:'waiting',detail:'Waiting for a review choice'}
const question={runId:run.runId,name:'confirm',askedAt:now(),request:{title:'Approve the fixture result?',choices:['Approve','Return']}}
const workflow=()=>({workflows:[{name:run.workflow,version:1,triggers:[]}],runs:[run],questions:run.status==='waiting'?[question]:[]})
const chunk=(kind:object)=>JSON.stringify({_tag:'Chunk',requestId:'1',values:[kind]})
function publishWorkflow(){
 for(const ws of watchers) ws.send(chunk(workflow()))
}

const modelSelection={instanceId:'codex',model:'gpt-5.4'}
const projects=['差旅助手','工作台','设计实验室'].map((title,i)=>({id:'p'+i,title,defaultModelSelection:modelSelection}))
const threads:any[]=[], feeds=new Map<string,any[]>()
function add(title:string,projectId:string,status:string,id=crypto.randomUUID()){
 const t={id,projectId,title,status,updatedAt:now(),modelSelection}
 threads.unshift(t);feeds.set(id,[]);return t
}
function append(t:any,text:string,user=false,id=crypto.randomUUID()){
 t.updatedAt=now();t.latestVisibleMessage={id,text,updatedAt:t.updatedAt}
 feeds.get(t.id)!.push({sourceThreadId:t.id,sourceItemId:id,visibility:'local',item:{
  id,messageId:id,threadId:t.id,type:user?'user_message':'assistant_message',text,
  phase:user?undefined:'final_answer',streaming:false
 }})
 sequence++
}
const a=add('修复周报导出','p1','running')
append(a,'请核对上个月的数据，确认导出的格式。',true)
append(a,'## 检查结果\n导出格式已经修复。\n- [x] 跨月日期\n- [ ] 空白行\n~~~ts\nconst fixture = true;\n~~~')
append(add('出差行程卡片','p0','completed'),'行程卡片已调整。现在可以直接看到登机时间。')
append(add('移动端导航','p2','completed'),'横向布局已经更新。')
append(add('周会摘要','p1','completed'),'本周的摘要已整理好。')
const json=(obj:any)=>Response.json(obj)
Bun.serve({hostname:'127.0.0.1',port:45820,async fetch(req,server){
 const p=new URL(req.url).pathname
 if(p==='/ws' && server.upgrade(req)) return
 if(p==='/.well-known/t3/environment') return json({
  environmentId,serverVersion:'0.1.18',label:'Isolated fixture',orchestrationProtocolVersion:2,
  capabilities:{threadStop:true,threadPinning:true,threadSnooze:true}
 })
 if(p==='/oauth/token') return json({token_type:'Bearer',access_token:'local-fixture'})
 if(p==='/api/auth/websocket-ticket') return json({ticket:'test'})
 if(p.endsWith('/shell')) return json({projects,threads,eventLogId,snapshotSequence:sequence})
 const id=p.split('/')[4]
 if(feeds.has(id))return json({threadId:id,eventLogId,snapshotSequence:sequence,
  projection:{thread:threads.find(t=>t.id===id),visibleTurnItems:feeds.get(id),runtimeRequests:[],runs:[]}})
 return new Response('missing',{status:404})
},websocket:{message(ws,msg){
 const frame=JSON.parse(msg.toString())
 if(frame._tag==='Ack') return
 if(frame._tag==='Interrupt') {watchers.delete(ws);return}
 const c=frame.payload
 const ok=(value:object={}) => ws.send(JSON.stringify({_tag:'Exit',requestId:'1',exit:{_tag:'Success',value}}))
 const fail=()=>ws.send(JSON.stringify({_tag:'Exit',requestId:'1',exit:{_tag:'Failure',cause:[]}}))
 if(frame.tag==='orchestration.subscribeShell'||frame.tag==='orchestration.subscribeThread'){
  ws.send(chunk({kind:'synchronized',eventLogId,throughSequence:sequence}));return
 }
 if(frame.tag==='workflows.subscribe'){watchers.add(ws);ws.send(chunk(workflow()));return}
 if(frame.tag==='workflows.get'){
  if(c.runId!==run.runId){fail();return}
  ok({run,steps:[{name:'check fixture',kind:'step',status:'completed',attempts:1,said:'Fixture checked'},
    {name:'confirm',kind:'ask',status:run.status==='waiting'?'running':'completed',attempts:1}],
    questions:workflow().questions,children:[]});return
 }
 if(frame.tag==='workflows.answer'){
  if(c.runId!==run.runId||c.name!==question.name||run.status!=='waiting'||!question.request.choices.includes(c.choice)){
   fail();return
  }
  run.status='completed';run.detail='Fixture choice recorded';ok();publishWorkflow();return
 }
 if(frame.tag==='workflows.cancel'){
  if(c.runId!==run.runId||run.status!=='waiting'){fail();return}
  run.status='cancelled';run.detail='Fixture run cancelled';ok();publishWorkflow();return
 }
 if(frame.tag==='orchestration.getArchivedShellSnapshot'){ok({threads:threads.filter(t=>t.archivedAt)});return}
 if(frame.tag==='projects.listEntries'){ok({entries:[{path:'note.md',kind:'file'}],truncated:false});return}
 if(frame.tag==='projects.readFile'&&c.relativePath==='note.md'){ok({relativePath:'note.md',contents:'# Fixture note',byteLength:14,truncated:false});return}
 if(!c){fail();return}
 if(c.type==='thread.create') add(c.title,c.projectId,'idle',c.threadId)
 if(c.type==='message.dispatch'){
  const t=threads.find(t=>t.id===c.threadId)
  append(t,c.text,true,c.messageId)
  t.status='running'
  setTimeout(()=>{t.status='completed';append(t,'已收到「'+c.text+'」。两项日期测试都已通过。')},1300)
 }
 if(c.type==='thread.archive'||c.type==='thread.unarchive'){
  const row=threads.find(t=>t.id===c.threadId)
  if(!row){fail();return}
  row.archivedAt=c.type==='thread.archive'?now():undefined
  sequence++
 }
 ok({sequence})
},close(ws){watchers.delete(ws)}}})
