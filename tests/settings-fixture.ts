// Include above the frame dispatcher in the loopback mock, create one state per mock process.
// const settingsFixture = new SettingsMock()
// if (settingsFixture.serve(frame.tag,c,ws,ok,fail,chunk)) return
// Add orchestration:operate to the fixture's /api/auth/session for the editor path.
// Add enabled:true,installed:true,models:[{slug:'gpt-5.4',name:'Fixture model'}] to the codex provider.
export class SettingsMock {
  // Provide both legacy and current fields. Older callers read provider labels, default
  // models and usage limits directly. Never replace the environment identity or its flags.
  config(base:any) {
    const model = {instanceId:'codex',model:'gpt-5.4'}
    const defaults = {
      defaultModelSelection:model, fallbackModelSelection:null, textGenerationModelSelection:model,
      sourceControlWriterModelSelection:model, reviewGuideModelSelection:model,
      favorites:[],providerModelPreferences:{codex:{hiddenModels:[],modelOrder:[]}},
      defaultRuntimeMode:'approval-required',defaultThreadEnvMode:'local',responseStreamingMode:'immediate',
      promptSuggestionsEnabled:true,worktreesDirectory:'/fixture/worktrees',fastWorktreeCheckout:false,
      newWorktreesStartFromOrigin:true,worktreeSubmodules:'none',threadGroupsEnabled:true,
      workflowsEnabled:true,backgroundCompactionEnabled:false,keepAwakeWhileAgentsWork:true,
      enableProviderUpdateChecks:true,continueThreadsAfterServerUpdate:false,
      speechModelId:'fixture-speech',speechAcceleration:'cpu',speechModelUnloadTimeout:'5m',
      textGenerators:{'qa-generator':{label:'QA text generator',kind:'openai',enabled:true}}
    }
    const capabilities={threadGroups:true,fastWorktreeCheckout:true,...base.environment?.capabilities}
    const providers=(base.providers || []).map((provider:any)=>{
      if(provider.instanceId!=='codex') return provider
      const models=Array.isArray(provider.models) ? [...provider.models] : []
      if(!models.some((item:any)=>item.slug==='gpt-5.4')) models.push({slug:'gpt-5.4',name:'Fixture model'})
      if(!models.some((item:any)=>item.slug==='qa-mini')) models.push({slug:'qa-mini',name:'QA mini'})
      return {driver:'codex',enabled:true,installed:true,displayName:'Fixture',version:'1.2.3',
        auth:{status:'authenticated'},nativeSessions:{canList:true},...provider,models}
    })
    return {...base,environment:{...base.environment,capabilities},providers,
      settings:{...defaults,...base.settings}}
  }

  speechModels() {
    return {models:[{id:'fixture-speech',name:'QA speech model',state:'installed',active:true,
      size:2097152,languages:['en','zh'],supportsStreaming:true,supportsTranslation:false}]}
  }

  tasks: any[] = [{
    id:'schedule-fixture',title:'Fixture daily report',prompt:'Read the sample',enabled:false,
    creationSource:'mobile',projectId:'p0',workspaceStrategy:{type:'root'},modelSelection:{instanceId:'codex',model:'gpt-5.4'},
    runtimeMode:'approval-required',interactionMode:'default',threadId:null,lastRunStatus:'never',
    schedule:{type:'fixed_time',timeOfDay:'09:30',weekdays:[1,3,5]},updatedAt:'2026-12-28T00:00:00.000Z'
  }]
  private commands = new Map<string,any>()
  private watchers = new Set<any>()
  private snapshot(){return {timeZone:'Asia/Shanghai',tasks:this.tasks}}
  serve(tag:string,c:any,ws:any,ok:(value:object)=>unknown,fail:()=>unknown,chunk:(data:object)=>string):boolean {
    // These synthetic reads have no fallback to a network, command or real Studio.
    const stamp = '2026-02-14T09:00:00.000Z'
    const expires = '2099-02-14T09:00:00.000Z'
    if (tag === 'subscribeAuthAccess') {
      ws.send(chunk({type:'snapshot',payload:{clientSessions:[{client:{label:'QA tablet',os:'HarmonyOS'},
        current:true,connected:true,issuedAt:stamp,lastConnectedAt:stamp,expiresAt:expires,
        scopes:['orchestration:read'],permissions:['orchestration:read','access:read']}],
        pairingLinks:[{label:'QA pending',createdAt:stamp,expiresAt:expires}]}}))
      return true
    }
    if (tag === 'peerLinks.list') {
      ok({links:[{label:'QA peer',status:'active',linkedAt:stamp,expiresAt:expires,access:'read-only'}]})
      return true
    }
    if (tag === 'server.discoverSourceControl') {
      ok({versionControlSystems:[{kind:'git',label:'QA Git',status:'available',version:{value:'2.49'}}],
        sourceControlProviders:[{kind:'github',label:'QA github',status:'available',version:{value:'2.66'},
          auth:{status:'authenticated',host:{value:'fixture.invalid'},account:{value:'qa-user'}}}]})
      return true
    }
    if (tag === 'issueTrackers.list') {
      ok({trackers:[{id:'qa-issues',displayName:'QA tracker',connected:true,account:'qa-user',
        scopes:[{name:'Fixture board'}]}],accounts:[]})
      return true
    }
    if (tag === 'server.getTraceDiagnostics') {
      ok({readAt:stamp,recordCount:81,failureCount:2,slowSpanCount:3,parseErrorCount:0})
      return true
    }
    if (tag === 'server.listTextGeneratorModels') {
      if (c?.id!=='qa-generator' || c.refresh !== false) fail()
      else ok({models:[{id:'qa-writer',name:'Fixture writer'}]})
      return true
    }
    if (tag === 'server.listAcpRegistrySessions') {
      if (c?.instanceId !== 'codex' || !['p0','p1','p2'].includes(c.projectId) ||
        (c.cursor && c.cursor!=='more-qa')) fail()
      else ok(c.cursor ? {sessions:[{title:'QA history two',updatedAt:stamp,importedThreadId:'fixture-thread'}]} :
        {sessions:[{title:'QA history one',updatedAt:stamp,importedThreadId:null}],nextCursor:'more-qa'})
      return true
    }
    if (tag === 'mcpGateway.servers') {
      ok({enabled:true,servers:[{name:'QA gateway',signIn:'anonymous',unavailable:false}]})
      return true
    }
    if (tag === 'scheduledTasks.subscribe') {
      this.watchers.add(ws)
      ws.send(chunk(this.snapshot()))
      return true
    }
    if (tag === 'vcs.listRefs') {
      if (!String(c.cwd).startsWith('/fixture/')) fail()
      else ok({isRepo:true,hasPrimaryRemote:true,nextCursor:null,totalCount:2,refs:[
        {name:'main',isDefault:true,current:true,worktreePath:c.cwd},
        {name:'feature/calendar',isDefault:false,current:false,worktreePath:null}]})
      return true
    }
    if (tag !== 'scheduledTasks.upsert') return false
    if (!c.commandId || !['p0','p1','p2'].includes(c.projectId) || !c.title || !c.prompt ||
      !c.modelSelection?.instanceId || !c.modelSelection?.model ||
      !['fixed_time','interval','once'].includes(c.schedule?.type) ||
      (c.schedule?.type==='once' && !(Date.parse(c.schedule.runAt)>Date.now())) || c.schedule?.everyMs < 60000) {
      fail()
      return true
    }
    if (this.commands.has(c.commandId)) { ok({task:this.commands.get(c.commandId)}); return true }
    const index = this.tasks.findIndex(task => task.id === c.id)
    if (c.id && (index < 0 || c.requireExisting !== true)) { fail(); return true }
    const task = {...(this.tasks[index] || {}),...c,id:c.id ?? crypto.randomUUID(),
      updatedAt:new Date().toISOString(),lastRunStatus:'never'}
    delete task.commandId
    delete task.requireExisting
    this.commands.set(c.commandId,task)
    if (index < 0) this.tasks.unshift(task)
    else this.tasks[index]=task
    this.watchers.forEach(client => {
      if(client.readyState !== 1) this.watchers.delete(client)
      else client.send(chunk(this.snapshot()))
    })
    ok({task})
    return true
  }
}
