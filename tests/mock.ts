import { ReviewMock } from './review-fixture'
const reviewFixture = new ReviewMock()
import {SettingsMock} from './settings-fixture'
const settingsFixture = new SettingsMock()
const sourcesQA:Record<string,any>={hub:{kind:'http',label:'Fixture source',enabled:true,url:'https://fixture.invalid/quota',managementKey:''}}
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
const projects=['差旅助手','工作台','设计实验室'].map((title,i)=>({id:'p'+i,title,workspaceRoot:'/fixture/'+i,defaultModelSelection:modelSelection}))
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
const a=add('修复周报导出','p1','running','qa-report')
a.pullRequests=[{projectId:'p1',host:'forge.test',repository:'qa/pocket',number:73,watch:false,snapshot:{state:'open',title:'QA change'}}]
a.delegatedFrom={environmentId:'mock-next',threadId:'agent-source',title:'Remote parent fixture'}
a.pendingBackgroundTasks=[{taskId:'qa-task',kind:'command',description:'QA build task',needsUserAction:true}]
append(a,'请核对上个月的数据，确认导出的格式。',true)
append(a,'## 检查结果\n导出格式已经修复。\n- [x] 跨月日期\n- [ ] 空白行\n~~~ts\nconst fixture = true;\n~~~\n[Open guide](./note.md)\n![Thread picture](picture.png)')
const probe=add('QA child inspector','p1','completed','qa-agent-read')
Object.assign(probe,{lineage:{parentThreadId:a.id,relationshipToParent:'subagent'}})
append(probe,'QA inspector detail')
append(add('出差行程卡片','p0','completed'),'行程卡片已调整。现在可以直接看到登机时间。')
append(add('移动端导航','p2','completed'),'横向布局已经更新。')
append(add('周会摘要','p1','completed'),'本周的摘要已整理好。')
threads[0].group={id:'group-example',name:'跨项目联调'}
a.group={id:'group-example',name:'跨项目联调'}
threads[1].group={id:'other',name:'移动开发'}
// Use generated loopback assets so the client has to load, decode and play real bytes.
if (Bun.which('ffmpeg') && (!Bun.file('.local/md-fixture.mp4').size || !Bun.file('.local/md-fixture.png').size)) {
 const ffmpeg=(expr:string,args:string[])=>{
  const process=Bun.spawnSync(['ffmpeg','-v','error','-y','-f','lavfi','-i',expr,...args])
  if(!process.success)throw new Error('ffmpeg is needed for simulator media fixtures')
 }
 ffmpeg('testsrc2=size=160x96:rate=10:duration=2',['-an','-c:v','libx264','-preset','veryfast','-movflags','+faststart','-pix_fmt','yuv420p','.local/md-fixture.mp4'])
 ffmpeg('color=c=teal:s=80x40',['-frames:v','1','.local/md-fixture.png'])
}
const demoHttps=process.env.POCKET_QA_HTTPS_IMAGE
const json=(obj:any)=>Response.json(obj)
Bun.serve({hostname:'127.0.0.1',port:45820,async fetch(req,server){
 const p=new URL(req.url).pathname
 if(p==='/api/pull-requests/diff' && req.method==='POST')return json(reviewFixture.diff(await req.json()))

 if(p==='/api/assets/fixture/picture.png'||p==='/api/assets/fixture/demo.mp4'){
  const video=p.endsWith('.mp4')
  const asset=Bun.file(video?'.local/md-fixture.mp4':'.local/md-fixture.png')
  const h={'Content-Type':video?'video/mp4':'image/png','Accept-Ranges':'bytes'}
  const range=req.headers.get('Range')?.match(/^bytes=(\d+)-(\d*)$/)
  if(range){
   const start=Number(range[1]),end=range[2]?Math.min(Number(range[2]),asset.size-1):asset.size-1
   return new Response(asset.slice(start,end+1),{status:206,headers:{...h,'Content-Range':'bytes '+start+'-'+end+'/'+asset.size}})
  }
  return new Response(asset,{headers:h})
 }
 if(p==='/ws' && server.upgrade(req)) return
 if(p==='/.well-known/t3/environment') return json({
  environmentId,serverVersion:'0.1.18',label:'Isolated fixture',orchestrationProtocolVersion:2,
  capabilities:{threadStop:true,threadPinning:true,threadSnooze:true,pullRequests:true,issues:true,threadPullRequests:true,threadPullRequestWatch:true}
 })
 if(p==='/oauth/token') return json({token_type:'Bearer',access_token:'local-fixture'})
 if(p==='/api/voice/models') return json(settingsFixture.speechModels())
 if(p==='/api/auth/session') return json({authenticated:true,permissions:['access:read','settings:write','terminal:read','diagnostics:read','filesystem:read','orchestration:read','orchestration:operate','source-control:write']})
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
 if(frame.tag==='filesystem.browse'){
   if(c.partialPath==='~/' || c.partialPath==='/') {ok({parentPath:'/fixture',entries:[{name:'QA folder',fullPath:'/fixture/1'}]});return}
   if(c.partialPath==='/fixture/1/'){ok({parentPath:'/fixture/1',entries:[]});return}
   fail();return
 }
 if(frame.tag==='subscribeTerminalMetadata'){
  ws.send(chunk({type:'snapshot',terminals:['term-1','term-2'].map(terminalId=>({threadId:a.id,terminalId,status:'running'}))}));return
 }
 if(frame.tag==='peerLinks.subscribeThread'){
  if(c.environmentId!=='mock-next'||c.threadId!=='agent-source'){fail();return}
  ws.send(chunk({kind:'snapshot',snapshotSequence:1,projection:{thread:{id:c.threadId},visibleTurnItems:[{
    sourceThreadId:c.threadId,sourceItemId:'qa-orig',visibility:'local',
    item:{type:'assistant_message',id:'qa-orig',threadId:c.threadId,messageId:'qa-orig',text:'Linked session fixture',phase:'final_answer',createdAt:now()}}]}}));return
 }
 if(frame.tag==='terminal.observe'){
  ws.send(chunk({type:'snapshot',snapshot:{threadId:c.threadId,terminalId:c.terminalId,status:'running',pid:11,cols:80,rows:24,history:'fixture output',sequence:1}}));return
 }
 if(frame.tag==='server.getWrappedHistory'){
  ok({threads:['fixture'],models:[{name:'fixture',family:'codex'}],prompts:Array.from({length:22},(_,i)=>({t:0,at:Date.now()-i*86400000,f:'codex',m:0,phone:1})),settled:[],turns:[],tasks:[]});return
 }
 if(reviewFixture.serve(frame.tag,c,ws,ok,fail,chunk)) return
 if(frame.tag==='server.updateSettings' && c?.patch?.usageLimitSources){
   for(const [key,value] of Object.entries(c.patch.usageLimitSources)){
    if(key!=='hub'){fail();return}
    if(value===null) delete sourcesQA[key]; else sourcesQA[key]=value
   }
   ok({usageLimitSources:sourcesQA});return
 }
 if(settingsFixture.serve(frame.tag,c,ws,ok,fail,chunk)) return
 if(frame.tag==='threadHandoff.options'){ok({options:[{environmentId:'mock-next',label:'QA laptop',projectId:'p1',reason:null}]});return}
 if(frame.tag==='guestShare.list'){ok({shares:[]});return}
 if(frame.tag==='guestShare.create'){ok({url:'https://fixture.invalid/guest',share:{id:'fake',messages:[],expiresAt:now()}});return}
 if(frame.tag==='threads.moveWorkspace'){
  const t=threads.find(t=>t.id===c.threadId)
  if(!t || !c.target?.type){fail();return}
  if(c.target.type==='project') t.projectId=c.target.projectId
  sequence++;ok({projectId:t.projectId,cwd:c.target.path||'/fixture/1'});return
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
 if(frame.tag==='projects.searchEntries'){
  if(c.limit!==200||c.cwd!=='/fixture/1'){fail();return}
  ok({entries:c.query==='fixture'?[{path:'src/fixture.txt',kind:'file'}]:[],truncated:false});return
 }
 if(frame.tag==='projects.listEntries'){
  // Omitted directoryPath requests a recursive index. Android explicitly sends "" for root.
  if(c.cwd!=='/fixture/1'||typeof c.directoryPath!=='string'){fail();return}
  if(c.directoryPath==='src'){
   ok({entries:[{path:'src/fixture.txt',kind:'file'}],truncated:false});return
  }
  if(c.directoryPath!==''){fail();return}
  const many=Array.from({length:80},(_,i)=>({path:'sample-'+i+'.txt',kind:'file'}))
  ok({entries:[{path:'src',kind:'directory'},{path:'note.md',kind:'file'},...(demoHttps?[{path:'online.md',kind:'file'}]:[]),...many],truncated:false});return
 }
 if(frame.tag==='assets.createUrl'){
  const asset=c.resource
  const threadMedia=asset?._tag==='media-file' && asset.threadId===a.id && asset.path==='picture.png'
  if(!threadMedia && (asset?._tag!=='draft-workspace-file'||asset.cwd!=='/fixture/1'||!['picture.png','demo.mp4'].includes(asset.path))){fail();return}
  ok({relativeUrl:'/api/assets/fixture/'+asset.path,expiresAt:Date.now()+60000});return
 }
 if(frame.tag==='projects.readFile'&&c.cwd==='/fixture/1'){
  const body=c.relativePath==='online.md'&&demoHttps?'# Direct HTTPS\n![Remote image]('+demoHttps+')':c.relativePath==='note.md'?'# Fixture note\n[Open nested](./src/fixture.txt#L1)\n![Diagram](picture.png)\n[Outside](../outside.txt)\n![Demo clip](demo.mp4)':c.relativePath==='src/fixture.txt'?'Nested fixture content':''
  if(!body){fail();return}
  ok({relativePath:c.relativePath,contents:body,byteLength:body.length,truncated:false});return
 }
 if(frame.tag==='server.getConfig'){
  const config=settingsFixture.config({environment:{environmentId,orchestrationProtocolVersion:2,label:'Isolated fixture',capabilities:{
    pullRequests:true,issues:true,threadPullRequests:true,threadPullRequestWatch:true,threadStop:true,threadPinning:true,threadSnooze:true}},usageLimitSources:[{id:'hub',kind:'http',label:'Fixture source',checkedAt:now(),accounts:[
    {id:'demo',driver:'codex',plan:'QA',models:['fixture'],usageLimits:{checkedAt:now(),windows:[{id:'day',label:'Daily',usedPercent:38}]}}]}],providers:[
    {instanceId:'codex',status:'ready',enabled:true,installed:true,models:[{slug:'gpt-5.4',name:'Fixture model'}],displayName:'Fixture',usageLimits:{checkedAt:now(),
     windows:[{id:'day',label:'Daily',usedPercent:15}]}}]})
  ok({...config,settings:{...config.settings,usageLimitSources:sourcesQA},usageLimitSources:(config.usageLimitSources || []).filter((s:any)=>!!sourcesQA[s.id])})
  return
 }
 if(frame.tag==='server.getUsageSummary'){
  ok({...c,contractVersion:6,buckets:[{day:c.sinceDay,provider:'codex',model:'fixture',
    totals:{uncachedInputTokens:240,cachedInputTokens:10,cacheCreationTokens:0,outputTokens:50},
    costUsd:0.03,unpricedRecords:0}],sources:[{status:'ok'}]});return
 }
 if(frame.tag==='pullRequests.list'||frame.tag==='issues.list'){
  ok({entries:[],providers:[],trackers:[],errors:[],nextCursors:{}});return
 }
 if(!c){fail();return}
 if(c.type==='thread.group.set'){
  const t=threads.find(t=>t.id===c.threadId)
  if(!t || JSON.stringify(t.group ?? null)!==JSON.stringify(c.expectedGroup)){fail();return}
  t.group=c.group; sequence++;ok({sequence});return
 }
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
