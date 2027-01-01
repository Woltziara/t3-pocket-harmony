import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import {createThread, pairing, verifiedEnvironment, selectModelOption, rpcFrame} from '../entry/src/main/ets/Wire.ts'
import {TaskDraft, taskLaunch, needsCheckout, checkoutTarget, selectedPaths, taskRepositories,
  taskClone, cloneProgress, repositoryLeaf, newTaskPath, canAddProject} from '../entry/src/main/ets/pages/TaskDraft.ts'

const model={instanceId:'fixture',model:'demo'}
const command=createThread('t','cmd','p','test',model)
const folders=Array.from({length:10},(_,i)=>({path:'/demo/'+i,name:String(i),state:'git'}))
const ref={name:'origin/main',isRemote:true,current:false,worktreePath:null}

test('root, current, existing checkout and worktree launch use distinct strategies',()=>{
  const draft=new TaskDraft()
  assert.equal(needsCheckout(ref,false),true)
  assert.equal(needsCheckout(ref,true),false)
  assert.equal(needsCheckout({...ref,current:true},false),false)
  const other={...ref,worktreePath:'/tmp/fixture'}
  assert.equal(needsCheckout(other,false),false)
  assert.throws(()=>checkoutTarget(other,undefined,false))
  assert.throws(()=>checkoutTarget(other,false,false))
  assert.equal(checkoutTarget(other,true,true),'')
  assert.equal(checkoutTarget({...other,current:true},true,false),'')
  assert.deepEqual(taskLaunch(command,draft).workspaceStrategy,{type:'root'})
  draft.branch='main'
  draft.worktreePath=checkoutTarget(other,true,false)
  assert.deepEqual(taskLaunch(command,draft).workspaceStrategy,{type:'existing_worktree',branch:'main',worktreePath:'/tmp/fixture'})
  draft.worktree=true
  assert.throws(()=>taskLaunch(command,draft))
  draft.repositoryCount=9
  assert.throws(()=>taskLaunch(command,draft))
  draft.repositories=[]
  draft.fromOrigin=true
  const message=JSON.parse(rpcFrame('orchestration.launchThread',taskLaunch(command,draft)))
  assert.deepEqual(message.payload.workspaceStrategy,{type:'worktree',baseRef:'main',startFromOrigin:true,repositories:[]})
  draft.repositories=['/demo/2']
  assert.deepEqual(taskLaunch(command,draft).workspaceStrategy.repositories,[{path:'/demo/2'}])
  draft.branch=''
  assert.throws(()=>taskLaunch(command,draft))
})

test('hidden, empty, reordered and removed repositories do not leak into strategy',()=>{
  assert.deepEqual(taskRepositories([...folders,{state:'git',hasCommits:false},{state:'missing'},{state:'plain'}]),folders)
  assert.deepEqual(selectedPaths(folders.slice(0,8)),folders.slice(0,8).map(row=>row.path))
  assert.deepEqual(selectedPaths(folders.slice(0,9)),[])
  assert.deepEqual(selectedPaths(folders,[]),[])
  assert.deepEqual(selectedPaths(folders,['/demo/7','stale','/demo/4','/demo/4']),['/demo/4','/demo/7'])
})

test('draft options flow through the launch without mutating the selected project default',()=>{
  const draft=new TaskDraft()
  draft.model=selectModelOption(model,'reasoningEffort','high')
  draft.mode='auto'
  draft.interaction='plan'
  const launch=taskLaunch(command,draft)
  assert.deepEqual(launch.modelSelection.options,[{id:'reasoningEffort',value:'high'}])
  assert.equal(launch.runtimeMode,'auto')
  assert.equal(launch.interactionMode,'plan')
  assert.equal(command.modelSelection.options,undefined)
  assert.equal(taskLaunch(command,new TaskDraft()).runtimeMode,command.runtimeMode)
})

test('fixture checks operation permissions before project creation and clone',()=>{
  for(const permissions of [[],['orchestration:read'],['source-control:write']]) {
    assert.equal(canAddProject(permissions,false),false)
    assert.equal(canAddProject(permissions,true),false)
  }
  assert.equal(canAddProject(['orchestration:operate'],false),true)
  assert.equal(canAddProject(['orchestration:operate'],true),false)
  assert.equal(canAddProject(['orchestration:operate','source-control:write'],true),true)
  assert.equal(newTaskPath('/code','  '),'')
  assert.equal(newTaskPath('/code','x'.repeat(201)),'')
  assert.equal(newTaskPath('/code','../Crème brûlée'),'/code/creme-brulee')
})

test('clone rejects incomplete or unsafe URLs and only tracks its own id through terminal states',()=>{
  for(const bad of ['a/b','https://a/b/../../c','file:///etc/passwd','https://user@host/org/repo.git',
    'http://host/org/repo.git','https://host/org/repo?x=token','https://host/org/repo;touch x']) {
    assert.equal(repositoryLeaf(bad),'')
    assert.throws(()=>taskClone('x',bad,'/tmp','2024-04-01T12:00:00.000Z'))
  }
  const source='https://git.example/fixture/branch.git'
  assert.equal(repositoryLeaf('git@github.com:org/demo.git'),'demo')
  const clone=taskClone('x',source,'/tmp/','2024-04-01T12:00:00.000Z')
  assert.equal(clone.destinationPath,'/tmp/branch')
  assert.equal(clone.remoteUrl,source)
  assert.ok(cloneProgress([{projectId:'y',phase:'done'}],'x'))
  assert.match(cloneProgress([{projectId:'x',phase:'running',percent:0}],'x'),/0%/)
  for(const phase of ['failed','cancelled','other']) assert.ok(cloneProgress([{projectId:'x',phase}],'x'))
  assert.equal(cloneProgress([{projectId:'x',phase:'done'}],'x'),'')
})

test('isolated direct pairing parses the cpolar URL and rejects foreign descriptors before switching',()=>{
  const pair=pairing('https://isolated.cpolar.example/pair#token=fake%2Bcode')
  assert.equal(pair.origin,'https://isolated.cpolar.example')
  assert.equal(pair.code,'fake+code')
  const desc={environmentId:'a',orchestrationProtocolVersion:2}
  assert.throws(()=>verifiedEnvironment(desc,'b'))
  assert.throws(()=>verifiedEnvironment({...desc,orchestrationProtocolVersion:1},'a'))
  assert.equal(verifiedEnvironment(desc,'a'),desc)
})

if (process.env.TASK_ANDROID_SOURCE) {
  const source=path=>readFileSync(process.env.TASK_ANDROID_SOURCE+'/'+path,'utf8')
  const run=(code,name)=>Function(stripTypeScriptTypes(code.replaceAll('export ',''))+'\nreturn '+name)()
  test('frozen Android slug previews, reserved names, fallback and path boundaries',()=>{
    const path=source('packages/shared/src/path.ts')
    const original=run(path.slice(path.indexOf('const WINDOWS_RESERVED_NAME'),path.indexOf('const SLASH_PREFIXED_WINDOWS_DRIVE_PATTERN')),'newProjectFolderName')
    for(const title of ['NUL','CON','Lpt9','项目','My Git','Ćafé Ø Łß','First’s second','---','a'.repeat(63)+'-b']) {
      assert.equal(newTaskPath('/code/',title),'/code/'+original(title))
    }
  })
  test('Android repository selection agrees at default boundary, clear, stale and all',()=>{
    const file=source('packages/client-runtime/src/state/threadRepositories.ts')
    const part=file.slice(file.indexOf('export function resolveWorktreeRepositorySelection'),file.indexOf('/** What a collapsed repository section'))
    const messages='const mSource=()=>"",msg=()=>"",plural=()=>"",part=()=>"";\n'
    const max=source('packages/contracts/src/workspaceFolders.ts').match(/export const TASK_FOLDER_DEFAULT_REPOSITORIES_MAX = \d+;/)[0]
    const original=run(messages+max+'\n'+part,'resolveWorktreeRepositorySelection')
    for(const count of [0,1,8,9,10]) {
      const rows=folders.slice(0,count)
      const choices=rows.map(row=>({repositoryPath:row.path,name:row.name}))
      for(const chosen of [undefined,[],['/demo/3','/demo/1','gone'],folders.map(row=>row.path)]) {
        const result=original({choices,chosen})
        assert.deepEqual(selectedPaths(rows,chosen),result.selected)
        assert.equal(result.needsChoice,chosen===undefined && count>8)
      }
    }
  })
}

// Execute the actual controller bodies; only the platform transports and state fields are replaced.
import * as controls from '../entry/src/main/ets/pages/TaskDraft.ts'
function controller(source,name,dependencies) {
  const text=readFileSync('entry/src/main/ets/pages/'+source+'.ets','utf8')
  const start=text.indexOf('  async '+name+'(')
  assert.ok(start>=0,name)
  const body=text.slice(start,text.indexOf('\n  }',start)+4)
  const code=stripTypeScriptTypes('class Page {\n'+body+'\n}')
  return Function(...Object.keys(dependencies),code+'\nreturn Page.prototype.'+name)(...Object.values(dependencies))
}

test('isolated checkout never writes on missing permission, stale pages, remote match or cancelled worktree',async()=>{
  for(const state of ['deny','stale','matched','fail','success','worktree']) {
    const draft=new TaskDraft()
    draft.branch='initial'
    draft.worktree=state==='worktree'
    const page={draft,pending:false,loading:false,session:{},root:true,cwd:'/fixture',generation:1,page:'branch'}
    const writes=[]
    const select=controller('TaskContext','selectRef',{...controls,
      sessionPermissions:async()=>state==='deny'?[]:['source-control:write'],
      studioRead:async(s,tag,q)=>{
        assert.equal(tag,'vcs.listRefs')
        if(state==='stale') page.generation++
        if(q.cursor===undefined) return {refs:[{name:'main-2'}],nextCursor:1}
        return {refs:state==='matched'?[{name:'main',upstreamRef:'refs/remotes/origin/main',current:true}]:[],nextCursor:null}
      },
      taskWrite:async(s,tag,payload)=>{
        writes.push({tag,payload})
        if(state==='fail') throw new Error('fixture refusal')
        return {refName:'main'}
      }
    })
    await select.call(page,ref)
    assert.equal(page.pending,false)
    assert.equal(writes.length,['success','fail'].includes(state)?1:0)
    if(writes.length) assert.deepEqual(writes[0],{tag:'vcs.switchRef',payload:{cwd:'/fixture',refName:'origin/main'}})
    if(['deny','fail','stale'].includes(state)) {
      assert.equal(draft.branch,'initial')
      assert.equal(page.page,'branch')
    } else {
      assert.equal(page.page,'')
      assert.equal(draft.branch,state==='worktree'?'origin/main':'main')
    }
  }
})

test('project creation handlers keep failures on the form, reject late grants and gate concurrent submission',async()=>{
  for(const mode of ['denied','stale','fail','clone','new']) {
    const page={pending:false,offline:false,creating:true,addMode:'project',taskSource:mode==='clone'?'目标':'新建',
      session:{},projects:[],taskRoot:'/fixtures',taskName:'Demo',taskRemote:'https://git.example/a/b.git',taskDestination:'/fixtures',
      watchTaskClone(id){this.watched=id},selectTaskProject(id){this.selected=id;this.addMode='thread'},sync(){this.synced=true}}
    const writes=[]
    const submit=controller('Index','submitTaskProject',{...controls,util:{generateRandomUUID:()=> 'isolated'},
      taskPermissions:async()=>{
        if(mode==='stale') page.session={}
        return mode==='denied'?[]:['orchestration:operate','source-control:write']
      },
      taskWrite:async(s,tag,input)=>{
        writes.push({tag,input})
        if(mode==='fail') throw new Error('fixture declined')
        return tag==='projectClone.start'?{projectId:input.projectId,cwd:input.destinationPath}:{projectId:'new',workspaceRoot:'/fixtures/demo'}
      }})
    await Promise.all([submit.call(page),submit.call(page)])
    assert.equal(page.pending,false)
    assert.equal(writes.length,['stale','denied'].includes(mode)?0:1)
    if(mode==='clone'||mode==='new') {
      assert.equal(page.synced,true)
      assert.equal(page.selected,page.projects[0].id)
      assert.equal(page.watched,mode==='clone'?'isolated':undefined)
      assert.equal(page.addMode,'thread')
      if(mode==='clone') assert.equal(writes[0].input.destinationPath,'/fixtures/b')
      else assert.deepEqual(writes[0],{tag:'projects.createNew',input:{name:'Demo'}})
    } else {
      assert.equal(page.addMode,'project')
      assert.equal(page.taskName,'Demo')
      assert.equal(page.projects.length,0)
    }
  }
})

test('pair and switch fixture returns to the source and does not replace a verified session on failure',async()=>{
  for(const result of ['ok','revoked','offline']) {
    const origin={workspaceKey:'a',origin:'https://a.example'}
    const target={workspaceKey:'b',origin:'https://b.example'}
    const page={busyAuth:false,pending:false,session:origin,savedKeys:()=>['a','b'],disabledStudios:()=>[],taskPicker:true,
      linkFromStudios:true,updatingPair:true,link:'https://b.example/pair#token=fake',
      enter(s){this.session=s;this.creating=false},rememberStudio(s){this.saved=s}}
    const verify=async()=>{ if(result!=='ok') throw new Error('fixture unavailable') }
    const change=controller('Index','switchStudio',{restore:async()=>result==='revoked'?null:target,describe:verify,fetchShell:verify,remember:verify})
    await change.call(page,'b')
    assert.equal(page.busyAuth,false)
    assert.equal(page.session,result==='ok'?target:origin)
    assert.equal(page.taskPicker,result!=='ok')
    page.session=origin
    page.taskPicker=false
    const pair=controller('Index','pair',{pairing,login:async()=>{await verify();return target}})
    await pair.call(page)
    assert.equal(page.busyAuth,false)
    assert.equal(page.session,result==='ok'?target:origin)
    assert.equal(page.taskPicker,result==='ok')
    assert.equal(page.saved,result==='ok'?target:undefined)
  }
})

test('a cancelled draft never receives late picture data',async()=>{
  for(const state of ['visible','switch','cancel','pick-cancel','denied']) {
    const picture={uri:'fixture://local/image',info:{type:'image'}}
    const page={creating:true,session:{},taskRequest:1,getUIContext(){return {getHostContext(){return {}}}}}
    const pick=controller('Index','pickTaskFile',{choose:async()=>{
      if(state==='switch') page.session={}
      if(state==='cancel') page.taskRequest++
      if(state==='denied') throw new Error('no media permission')
      return state==='pick-cancel'?undefined:picture
    }})
    await pick.call(page,false)
    assert.equal(page.taskPhoto,state==='visible'?picture:undefined)
    if(state==='denied') assert.ok(page.feedback)
  }
})
import {projectCreate} from '../entry/src/main/ets/Wire.ts'

test('actual local picker rejects stale listing, avoids duplicates and keeps a refused project retryable',async()=>{
  const page={session:{},pending:false,folderRequest:0,folderEntries:[],projects:[],folderPath:'/',folderName:'',makeFolder:false,
    folderAlreadyAdded(){return this.projects.some(p=>p.workspaceRoot===this.folderPath)},
    selectTaskProject(id){this.selected=id},sync(){this.synced=true},
    getUIContext(){return {getFocusController(){return {clearFocus(){}}}}}}
  let answer
  const browse=controller('Index','browse',{fetchFolders:async(s,path)=>{
    if(path==='/slow') return new Promise(resolve=>{answer=resolve})
    return {parentPath:path,entries:[{name:'.meta'},{name:'project'}]}
  }})
  const obsolete=browse.call(page,'/slow')
  await browse.call(page,'/fixture')
  answer({parentPath:'/old',entries:[]})
  await obsolete
  assert.equal(page.folderPath,'/fixture')
  assert.deepEqual(page.folderEntries,[{name:'project'}])
  const writes=[]
  const create=controller('Index','createProject',{projectCreate,util:{generateRandomUUID:()=>'fixture'},
    addProject:async(s,input)=>{
      writes.push(input.workspaceRoot)
      if(writes.length===1) throw new Error('fixture denied')
      return {workspaceRoot:input.workspaceRoot,id:input.projectId,title:'Demo'}
    }})
  page.makeFolder=true
  for(const folder of ['','..','../escape','project']) {
    page.folderName=folder
    await create.call(page)
  }
  assert.equal(writes.length,0)
  page.makeFolder=false
  await create.call(page)
  assert.equal(page.pending,false)
  assert.equal(page.projects.length,0)
  await create.call(page)
  assert.equal(page.selected,'fixture')
  await create.call(page)
  assert.equal(page.projects.length,1)
  assert.deepEqual(writes,['/fixture','/fixture'])
})

test('isolated source capability refresh ignores late grants and preserves the connected Studio on error',async()=>{
  for(const canceled of [false,true]) {
    const page={taskRequest:0,session:{},taskScopes:[],taskRoot:''}
    let answer
    const inspect=controller('Index','loadTaskSources',{...controls,taskPermissions:async()=>['orchestration:operate'],
      queryStudio:async(s,tag)=>{
        assert.equal(tag,'server.getConfig')
        return new Promise(resolve=>{answer=resolve})
      }})
    const work=inspect.call(page)
    await Promise.resolve()
    if(canceled) page.taskRequest++
    answer({newProjectsRoot:'/projects'})
    await work
    assert.equal(page.taskRoot,canceled?'':'/projects')
  }
})

test('repository lookup fixture advances only with a validated destination URL',async()=>{
  for(const remote of ['https://git.example/org/fixture.git','javascript:payload','refused']) {
    const page={pending:false,taskSource:'远端',taskRemote:'org/fixture',session:{},taskRoot:'/home/demo'}
    const lookup=controller('Index','resolveTaskRemote',{...controls,queryStudio:async(s,tag,input)=>{
      assert.equal(tag,'sourceControl.lookupRepository')
      assert.deepEqual(input,{provider:'github',repository:'org/fixture'})
      if(remote==='refused') throw new Error('fixture denied')
      return {url:remote}
    }})
    await lookup.call(page)
    assert.equal(page.pending,false)
    assert.equal(page.taskSource,repositoryLeaf(remote)?'目标':'远端')
    assert.equal(page.taskRemote,repositoryLeaf(remote)?remote:'org/fixture')
    if(!repositoryLeaf(remote)) assert.ok(page.feedback)
  }
})

test('a disabled saved Studio cannot be selected from the new task chooser',async()=>{
  const original={workspaceKey:'first'}
  const page={session:original,disabledStudios:()=>['idle'],savedKeys:()=>['first','idle']}
  const change=controller('Index','switchStudio',{restore:async()=>assert.fail('disabled studio queried')})
  await change.call(page,'idle')
  assert.match(page.authError,/启用/)
  assert.equal(page.session,original)
})
