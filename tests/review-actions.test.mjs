import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { createContext,runInContext } from 'node:vm'

// Execute the actual ArkUI event handlers against an in-memory Studio. No sessions, sockets,
// filesystem RPCs, or credential access are available inside the isolated context.
const read = name => readFileSync(new URL('../entry/src/main/ets/pages/Review'+name,import.meta.url),'utf8')
const source = read('Panel.ets')
function compile(text) {
  return stripTypeScriptTypes(text.replace(/^import .*?from .*?$/gms,'').replace(/^export /gm,''),
    {mode:'strip'})
}
const handlers = source.replace(/  @Builder\n  [^\n]*\n.*?\n  }/gs,'')
  .replace(/  build\(\) \{.*/s,'}').replace('@Component','').replace('export struct','class')
  .replace(/@(State|Prop|BuilderParam) /g,'').replace(/^const \w+ = \$r.*$/gm,'')
const model = [read('Data.ts'),read('Actions.ts'),handlers].map(compile).join('\n')
const pr = {projectId:'p',host:'forge.test',repository:'a/b',number:2}
const issue = {projectId:'p',tracker:'github',scope:'a/b',host:'forge.test',key:'7'}
const detail = {...pr,title:'before',body:'original',state:'open',headSha:'head1',provider:'github',
  capabilities:{edit:{changeRequest:true},labels:true,review:{inlineComment:true,verdicts:['approve','comment'],resolve:true,reply:true},
    reviewers:{request:true},comment:true,actions:['merge'],mergeMethods:['merge','squash']},
  viewerPermissions:{comment:true,resolve:true,editChangeRequest:true,requestReviewers:true,
    verdicts:['comment'],actions:['merge'],labels:true},mergeCapabilities:{merge:false,squash:true}}
const bug = {...issue,title:'issue',state:{name:'todo'},states:[{name:'todo'},{name:'done'}],
  writable:true,capabilities:{labels:true,assignees:true,edit:true,comment:true},
  viewerPermissions:{labels:true,assignees:true,edit:true,comment:true,setState:true},
  labels:[{name:'old'}],assignees:[{login:'dev'}]}
const full = ['source-control:write','orchestration:operate']
const plain = x => JSON.parse(JSON.stringify(x))
function setup(data=detail) {
  const calls=[]
  const ctx=createContext({
    Scroller:class {scrollTo(){} currentOffset(){return {yOffset:10}} scrollToIndex(){}},
    setTimeout:()=>0,clearTimeout(){},util:{generateRandomUUID:()=> 'test-uuid'},
    sessionPermissions:async()=>full,
    studioRead:async (_,method,input)=>{
      calls.push([method,plain(input)])
      if (method.endsWith('.detail')) return structuredClone(data)
      if (method==='pullRequests.reviewerCandidates') return {candidates:[
        {kind:'user',id:'1',login:'p1',isRequested:true},{kind:'team',id:'1',login:'team',isRequested:false}]}
      if (method==='pullRequests.labelCandidates') return {candidates:[
        {name:'backend',isApplied:true},{name:'ui',isApplied:false}]}
      if (method==='issues.candidates') return {assignees:[{id:'u1',login:'added'}],labels:[{name:'new'}]}
      if (method==='pullRequests.activity') return {reviewThreads:[{id:'t',comments:[]}]}
      if (method==='pullRequests.reviewGuide') return {guide:{headSha:'head1',stops:[{title:' A'},{title:' B'}]}}
      if (method==='orchestration.getTurnDiff') return {...input,diff:'diff --git a/a b/a\n@@ -0 +1 @@\n+change'}
      if (method==='vcs.refreshStatus') return {isRepo:true,refName:'main',workingTree:{files:[{path:'one'},{path:'two'}]}}
      if (method==='vcs.listRefs') return {isRepo:true,refs:[{name:'dev'}]}
      if (method==='vcs.switchRef') return {refName:input.refName}
      return {}
    }
  })
  const panel = runInContext(model + '\nnew ReviewPanel()',ctx)
  Object.assign(panel,{session:{},ref:data.key ? issue : pr,projectId:'p',title:data.key ? '问题' : 'PR',scopes:full})
  return {panel,calls,ctx}
}
const settle = () => new Promise(done => setImmediate(done))
async function save(panel) {
  await panel.perform(()=>panel.saveForm())
  await settle()
}

test('source control access requires the paired scope, writable project and viewer permission',async()=>{
  const {panel,ctx,calls}=setup()
  await panel.load()
  assert.deepEqual(plain(panel.rights.verdicts),['comment'])
  assert.deepEqual(plain(panel.rights.merge),['squash'])
  panel.form('编辑标题')
  panel.textValue='new title'
  ctx.sessionPermissions=async()=>[]
  await save(panel)
  assert.equal(calls.length,1)
  assert.ok(panel.actionError)
  assert.equal(panel.textValue,'new title')
  ctx.sessionPermissions=async()=>full
  await save(panel)
  assert.deepEqual(calls[1],['pullRequests.update',{...pr,title:'new title'}])
  assert.equal(panel.dialog,'')
  const other=setup({...bug,writable:false})
  await other.panel.load()
  assert.equal(other.panel.rights.edit,false)
  assert.equal(other.panel.rights.labels,false)
  assert.equal(other.panel.rights.assignees,false)
})

test('reply and resolution return to activity, edit rejects empty title, issue state uses host workflow',async()=>{
  const {panel,calls}=setup()
  await panel.load()
  panel.open('动态')
  await settle()
  panel.open('讨论',panel.rows[0])
  panel.form('回复讨论')
  panel.textValue='check'
  await save(panel)
  assert.equal(panel.title,'动态')
  assert.deepEqual(calls.at(-2),['pullRequests.replyToThread',{...pr,threadId:'t',body:'check'}])
  panel.open('讨论',panel.rows[0])
  panel.form('解决讨论')
  await save(panel)
  assert.deepEqual(calls.at(-2),['pullRequests.setThreadResolution',{...pr,threadId:'t',resolved:true}])
  const other=setup(bug)
  await other.panel.load()
  other.panel.form('编辑标题')
  other.panel.textValue=' '
  await save(other.panel)
  assert.equal(other.calls.length,1)
  other.panel.back()
  other.panel.form('修改状态','done')
  await save(other.panel)
  assert.deepEqual(other.calls[1],['issues.setState',{...issue,state:'done'}])
})

test('reviewer identity includes kind, removals precede requests, issue assignees retain held login',async()=>{
  for (const [title,data] of [['审阅者',detail],['标签',detail],['负责人',bug],['标签',bug]]) {
    const {panel,calls}=setup(data)
    await panel.load()
    panel.open(title)
    await settle()
    panel.rows.forEach(row=>panel.toggleChoice(row))
    panel.form('保存选择')
    await save(panel)
    assert.equal(panel.title,data.key?'问题':'PR',panel.actionError)
    if (title==='审阅者') {
      assert.deepEqual(calls[2],['pullRequests.requestReviewers',{...pr,requested:false,reviewers:[{id:'1',kind:'user'}]}])
      assert.deepEqual(calls[3],['pullRequests.requestReviewers',{...pr,requested:true,reviewers:[{id:'1',kind:'team'}]}])
    } else if (title==='负责人') assert.deepEqual(calls[2],['issues.update',{...issue,assignees:['dev','u1']}])
    else if (data.key) assert.deepEqual(calls[2],['issues.update',{...issue,labels:['old','new']}])
    else {
      assert.deepEqual(calls[2],['pullRequests.setLabels',{...pr,labels:['backend'],applied:false}])
      assert.deepEqual(calls[3],['pullRequests.setLabels',{...pr,labels:['ui'],applied:true}])
    }
  }
})

test('inline drafts survive a stale head and clear only on acknowledged review',async()=>{
  const data=structuredClone(detail)
  const {panel,calls}=setup(data)
  await panel.load()
  panel.open('文件',{path:'x',diff:'@@ -1 +1 @@\n-a\n+b'})
  panel.selectLine(2)
  panel.startInline(-1)
  panel.textValue='line'
  panel.saveInline()
  assert.equal(panel.inlineNotes.length,1)
  panel.back()
  panel.chooseReview('comment')
  data.headSha='head2'
  await save(panel)
  assert.equal(panel.inlineNotes.length,1)
  assert.ok(panel.actionError)
  assert.ok(!calls.some(([method])=>method==='pullRequests.submitReview'))
  data.headSha='head1'
  await save(panel)
  assert.equal(panel.inlineNotes.length,0)
  assert.deepEqual(calls.at(-2),['pullRequests.submitReview',{...pr,expectedHeadSha:'head1',body:'',
    verdict:'comment',comments:[{path:'x',position:{kind:'added',newLine:1},body:'line'}]}])
})

test('commit selection, expected branch, stream failure and isolated success without writing Git',async()=>{
  const {panel,ctx,calls}=setup()
  Object.assign(panel,{title:'Git',ref:{projectId:'p'},cwd:'/sandbox',threadId:'test',reviewTurns:[2]})
  let closed=false
  panel.close=()=>{closed=true}
  await panel.load()
  panel.turn=2
  panel.open('轮次更改')
  await settle()
  assert.equal(panel.files.length,1)
  panel.back()
  panel.beginCommit()
  panel.togglePath('two')
  panel.commitText='summary'
  panel.confirmGit('commit')
  const writes=[]
  ctx.subscribe=(_,method,input,receive)=>{
    writes.push([method,plain(input)])
    queueMicrotask(()=>receive({...input,kind:writes.length===1?'action_failed':'action_finished',
      message:'stopped',result:{action:input.action}}))
    return ()=>{}
  }
  await panel.perform(()=>panel.runGit(false))
  assert.equal(panel.commitText,'summary')
  assert.equal(panel.actionError,'stopped')
  assert.equal(closed,false)
  assert.deepEqual(writes[0][1].filePaths,['one'])
  assert.equal(writes[0][1].expectedBranch,'main')
  panel.status.refName='other'
  await panel.perform(()=>panel.runGit(false))
  assert.equal(writes.length,1)
  panel.status.refName='main'
  await panel.perform(()=>panel.runGit(false))
  assert.equal(closed,true)
  assert.equal(panel.commitText,'')
  assert.equal(calls.length,2)
})

test('guide steps, file search and comment drafts navigate back without dispatch',async()=>{
  const {panel,ctx,calls}=setup()
  await panel.load()
  panel.open('审查导读')
  await settle()
  assert.equal(panel.rows.length,2)
  panel.open('导读章节',panel.rows[0])
  panel.nextStop()
  assert.equal(panel.selected.title,' B')
  panel.back()
  assert.equal(panel.title,'审查导读')
  panel.back()
  panel.form('发表评论')
  panel.textValue='preserved'
  panel.drafts.set(panel.draftKey,panel.textValue)
  ctx.studioRead=async()=>{throw new Error('unavailable')}
  await save(panel)
  assert.ok(panel.actionError)
  panel.back()
  panel.form('发表评论')
  assert.equal(panel.textValue,'preserved')
  panel.back()
  assert.equal(calls.length,2)
  assert.equal(panel.title,'PR')
})

test('branch switch and PR association need orchestration permission and return fresh state',async()=>{
  const {panel,ctx,calls}=setup()
  Object.assign(panel,{title:'Git',ref:{projectId:'p'},cwd:'/sandbox',threadId:'t'})
  const sync=[]
  panel.syncReviewBranch=async name=>{sync.push(name)}
  await panel.load()
  panel.open('分支')
  await settle()
  panel.form('切换分支','dev')
  ctx.sessionPermissions=async()=>[full[0]]
  await panel.perform(()=>panel.switchBranch(panel.textValue,false))
  assert.ok(panel.actionError)
  assert.equal(calls.length,2)
  ctx.sessionPermissions=async()=>full
  await panel.perform(()=>panel.switchBranch(panel.textValue,false))
  await settle()
  assert.deepEqual(sync,['dev'])
  assert.deepEqual(calls[2],['vcs.switchRef',{cwd:'/sandbox',refName:'dev'}])
  assert.equal(panel.title,'Git')
  panel.mayLink=true
  panel.mayWatch=true
  panel.open('关联 PR')
  panel.form('关联请求')
  panel.textValue='https://forge.test/a/b/pull/2'
  await save(panel)
  assert.equal(panel.rows.length,1,panel.actionError)
  panel.selected=panel.rows[0]
  panel.form('监视请求')
  await save(panel)
  assert.equal(calls.at(-1)[1].watching,true)
  panel.form('取消关联')
  await save(panel)
  assert.equal(panel.rows.length,0)
})

test('pending request isolation: an older studio reply cannot replace the reopened source',async()=>{
  const {panel,ctx}=setup()
  let finish
  ctx.studioRead=()=>new Promise(resolve=>{finish=resolve})
  const pending=panel.load()
  panel.back()
  panel.data={projectId:'p',title:'next'}
  finish(detail)
  await pending
  assert.equal(panel.data.title,'next')
})

test('QA fixture handler and real component roundtrip for PR, issue, and Git',async()=>{
  const fixture=runInContext(compile(readFileSync(new URL('./review-fixture.ts',import.meta.url),'utf8'))+'\nnew ReviewMock()',createContext())
  const rpc=(method,args)=>new Promise((ok,fail)=>{
   if(!fixture.serve(method,args,{},r=>ok(structuredClone(r)),()=>fail(new Error(method)),()=>''))fail(new Error(method))
  })
  const {panel,ctx}=setup()
  ctx.studioRead=async(_,method,args)=>rpc(method,args)
  ctx.studioPrDiff=async(_,args)=>fixture.diff(args)
  Object.assign(panel,{projectId:'p1',ref:fixture.ref,scopes:full})
  await panel.load()
  assert.equal(panel.data.title,'QA change',panel.error)
  assert.equal(panel.rights.inline,true)
  panel.open('更改文件')
  await settle()
  assert.equal(panel.files.length,1,panel.error)
  await panel.load(true)
  assert.equal(panel.files.length,2)
  panel.showFile(panel.files[0])
  panel.selectLine(panel.lines.findIndex(r=>r.text==='+after'))
  panel.startInline(-1)
  panel.textValue='QA inline'
  panel.saveInline()
  assert.equal(panel.inlineNotes.length,1,panel.actionError)
  panel.back()
  panel.chooseReview('comment')
  await save(panel)
  assert.equal(panel.inlineNotes.length,0,panel.actionError)
  panel.open('动态')
  await settle()
  assert.equal(panel.rows.length,1,panel.error)
  panel.open('讨论',panel.rows[0])
  await panel.load(true)
  assert.equal(panel.rows.length,2,panel.error)
  assert.equal(panel.rows[1].body,'QA page two')
  assert.equal(panel.data.nextCursor,null)
  panel.form('回复讨论')
  panel.textValue='QA reply'
  await save(panel)
  assert.equal(panel.title,'动态',panel.actionError)
  panel.back()
  for(const page of ['审阅者','标签']){
   panel.open(page)
   await settle()
   assert.equal(panel.rows.length,1,panel.error)
   assert.equal(panel.canPick(),true,page)
   panel.toggleChoice(panel.rows[0])
   panel.form('保存选择')
   await save(panel)
   assert.equal(panel.title,'PR',panel.actionError)
   if(page==='审阅者')assert.equal(panel.data.reviewers[0]?.login,'qa-reviewer')
   else assert.equal(panel.data.labels[0]?.name,'qa-ui')
  }
  panel.open('审查导读')
  await settle()
  assert.equal(panel.rows.length,2,panel.error)
  panel.back()
  Object.assign(panel,{title:'问题',ref:fixture.issue})
  await panel.load()
  assert.equal(panel.data.title,'QA issue',panel.error)
  assert.ok(panel.rights.edit)
  for(const page of ['负责人','标签']){
   panel.open(page)
   await settle()
   assert.equal(panel.rows.length,1,panel.error)
   panel.toggleChoice(panel.rows[0])
   panel.form('保存选择')
   await save(panel)
   assert.equal(panel.title,'问题',panel.actionError)
  }
  assert.equal(panel.data.labels.length,1)
  assert.equal(panel.data.assignees.length,1)
  assert.equal(panel.data.assignees[0].login,'qa-user')
  Object.assign(panel,{title:'Git',ref:{projectId:'p1'},cwd:'/fixture/1',threadId:'t'})
  await panel.load()
  assert.equal(panel.status.isRepo,true,panel.error)
  panel.beginCommit()
  panel.togglePath('src/two.ts')
  panel.confirmGit('commit')
  ctx.subscribe=(_,method,args,receive)=>{fixture.serve(method,args,{send:receive},()=>{},()=>{throw new Error('failed')},r=>r);return ()=>{}}
  await panel.perform(()=>panel.runGit(false))
  assert.equal(panel.commitText,'',panel.actionError)
  assert.equal(fixture.files.length,1,panel.actionError)

})

test('single-owner issue trackers replace the held assignee and permit explicit removal',async()=>{
  for (const tracker of ['linear','jira','azure-devops']) {
    const {panel,calls}=setup({...bug,tracker})
    panel.ref={...issue,tracker}
    await panel.load()
    panel.open('负责人')
    await settle()
    panel.toggleChoice(panel.rows[0])
    assert.deepEqual(plain(panel.choices),['added'])
    panel.form('保存选择')
    await save(panel)
    assert.deepEqual(calls[2],['issues.update',{...issue,tracker,assignees:['u1']}])
  }
})

test('a failed picker second batch is retried independently and scope revocation fails closed',async()=>{
  const {panel,ctx,calls}=setup()
  await panel.load()
  panel.open('标签')
  await settle()
  panel.rows.forEach(row=>panel.toggleChoice(row))
  const before=ctx.studioRead
  let denied=true
  const attempts=[]
  ctx.studioRead=async (session,method,input)=>{
    if(method==='pullRequests.setLabels'){
      attempts.push(input.applied)
      if (input.applied && denied) throw new Error('denied')
    }
    return before(session,method,input)
  }
  panel.form('保存选择')
  await save(panel)
  assert.equal(panel.actionError,'denied')
  assert.equal(panel.title,'标签')
  assert.deepEqual(attempts,[false,true])
  ctx.sessionPermissions=async()=>[]
  await save(panel)
  assert.deepEqual(attempts,[false,true])
  denied=false
  ctx.sessionPermissions=async()=>full
  await save(panel)
  assert.equal(panel.title,'PR')
  assert.deepEqual(attempts,[false,true,true])
  assert.equal(calls.filter(([method])=>method==='pullRequests.setLabels').length,2)
})

test('out-of-range or cross-hunk inline selections never create misplaced drafts',async()=>{
  const {panel}=setup({...detail,capabilities:{...detail.capabilities,review:{...detail.capabilities.review,rangeComment:true}}})
  await panel.load()
  panel.open('文件',{path:'x',diff:'@@ -1 +1 @@\n-a\n+b\n@@ -20 +20 @@\n-c\n+d'})
  panel.selectLine(2)
  panel.selectLine(5)
  panel.startInline(-1)
  panel.textValue='range'
  panel.saveInline()
  assert.ok(panel.actionError)
  assert.equal(panel.inlineNotes.length,0)
})

test('branch fixture keeps the schedule project independent from review state',()=>{
  const fixture=runInContext(compile(readFileSync(new URL('./review-fixture.ts',import.meta.url),'utf8'))+'\nnew ReviewMock()',createContext())
  const unexpected=()=>assert.fail('foreign project request intercepted')
  for (const tag of ['pullRequests.list','issues.list']) {
    let page
    fixture.serve(tag,{},null,result=>{page=result},unexpected)
    assert.deepEqual(plain(page.entries.map(row=>row.projectId)),['p1'])
    fixture.serve(tag,{projectId:'p0'},null,result=>{page=result},unexpected)
    assert.equal(page.entries.length,0)
  }
  assert.equal(fixture.serve('vcs.listRefs',{cwd:'/fixture/0'},null,unexpected,unexpected),false)
  let branch
  fixture.serve('vcs.listRefs',{cwd:'/fixture/1'},null,rows=>{branch=rows},unexpected)
  assert.ok(branch.refs.some(row=>row.name==='qa/ref'))
})

test('discussion and issue builders subscribe directly to refreshed rows and key content changes',()=>{
  assert.match(source,/ForEach\(activity \? .*this\.data\.comments.* : this\.rows,/)
  assert.match(source,/row\.id \|\| index,row\.createdAt,row\.body/)
  assert.equal((source.match(/this\.comments\(false\)/g)||[]).length,2)
})
