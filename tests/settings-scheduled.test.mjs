import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { TaskDraft, validateTask, taskChanges, taskPayload, taskStatus, scheduledLabel } from '../entry/src/main/ets/SettingsTasks.ts'

const projects = [{id:'A',title:'First'},{id:'B',title:'Second',archivedAt:'2026-02-10'}]
const models = [{instanceId:'foo',model:'one'}, {instanceId:'bar',model:'one'}]
const threads = [{id:'t',projectId:'A'},{id:'other',projectId:'C'}]
const valid = () => Object.assign(new TaskDraft(),{title:' Daily ',prompt:' check ',projectId:'A',model:models[0]})

test('new task validation handles missing and stale choices at action time', () => {
  const error = draft => validateTask(draft,projects,threads,models)
  assert.equal(error(valid()),'')
  assert.match(error(Object.assign(valid(),{title:'   '})),/名称/)
  assert.match(error(Object.assign(valid(),{projectId:'B'})),/项目/)
  assert.match(error(Object.assign(valid(),{threadId:'other'})),/会话/)
  assert.match(error(Object.assign(valid(),{model:{instanceId:'old',model:'one'}})),/模型/)
  assert.match(error(Object.assign(valid(),{workspaceType:'worktree',baseRef:''})),/分支/)
  for (const bad of ['0','10.5','1e2','-2','1 '.trimStart(),'99999999999999999']) {
    assert.match(error(Object.assign(valid(),{minutes:bad})),/分钟/)
  }
  const daily = Object.assign(valid(),{scheduleType:'fixed_time',timeOfDay:'23:59',weekdays:[2,4]})
  assert.equal(error(daily),'')
  assert.deepEqual(taskPayload(daily,'guid',{}).schedule,{type:'fixed_time',timeOfDay:'23:59',weekdays:[2,4]})
  daily.timeOfDay = '24:00'
  assert.match(error(daily),/时间/)
})

test('new task is paused, sets command id, picks branch and uses the selected instance', () => {
  const draft = valid()
  draft.minutes = '75'
  draft.model = models[1]
  draft.workspaceType = 'worktree'
  draft.baseRef = 'topic/search'
  const value = taskPayload(draft,'a',{scheduledTaskThreadModes:true})
  assert.equal(value.commandId,'a')
  assert.equal(value.creationSource,'mobile')
  assert.equal(value.threadMode,'new_thread')
  assert.equal(value.enabled,false)
  assert.equal(value.modelSelection.instanceId,'bar')
  assert.equal(value.runtimeMode,'approval-required')
  assert.deepEqual(value.schedule,{type:'interval',everyMs:4500000})
  assert.deepEqual(value.workspaceStrategy,{type:'worktree',baseRef:'topic/search',startFromOrigin:true})
})

test('edits cannot recreate missing tasks or silently rebind a changed thread', () => {
  const original = {...taskPayload(valid(),'a',{}),id:'old',threadId:'t',updatedAt:'v1',
    threadMode:'fresh_session',runtimeMode:'approval-required'}
  const draft = new TaskDraft(original)
  assert.equal(taskChanges(draft,[original]),'')
  assert.match(taskChanges(draft,[]),/移除/)
  assert.match(taskChanges(draft,[{...original,updatedAt:'v2'}]),/变化/)
  assert.match(taskChanges(draft,[{...original,threadId:'fresh'}]),/变化/)
  assert.equal(taskPayload(draft,'b',{scheduledTaskThreadModes:true}).threadMode,'fresh_session')
  draft.threadId = ''
  const value = taskPayload(draft,'b',{})
  assert.equal(value.unbindThread,true)
  assert.equal(value.requireExisting,true)
  assert.equal(value.id,'old')
  assert.equal(value.commandId,'b')
  assert.equal(taskStatus({...original,enabled:true,lastRunQueued:true}),'排队中')
  assert.match(scheduledLabel({type:'interval',everyMs:120000}),/2 分钟/)
})

test('component wires official Studio methods, separate pickers and explicit confirmation', () => {
  const source = readFileSync(new URL('../entry/src/main/ets/pages/SettingsTaskEditor.ets',import.meta.url),'utf8')
  for (const method of ['scheduledTasks.subscribe','scheduledTasks.upsert','vcs.listRefs','server.getConfig']) {
    assert.ok(source.includes("'" + method + "'"))
  }
  for (const page of ['model','branch','project','thread']) assert.ok(source.includes("this.setPage('" + page + "')"))
  assert.match(source,/action:\(\) => \{ if \(version === this.version\) this.commit\(\)/)
  assert.match(source,/this\.saving \|\| this\.editError\(\)/)
  assert.doesNotMatch(source,/scheduledTasks\.(delete|runNow|setEnabled)/)
})

import { taskDraftKey } from '../entry/src/main/ets/SettingsTasks.ts'

test('untouched editor and reverting a change return silently, draft data prompts before discard', () => {
  const draft = new TaskDraft()
  draft.projectId = projects[0].id
  draft.model = models[0]
  const baseline = taskDraftKey(draft)
  draft.title = ''
  draft.minutes = '60'
  draft.model = {...models[0]}
  assert.equal(taskDraftKey(draft),baseline)
  draft.title = 'A'
  assert.notEqual(taskDraftKey(draft),baseline)
  draft.title = ''
  assert.equal(taskDraftKey(draft),baseline)
  draft.model = models[1]
  assert.notEqual(taskDraftKey(draft),baseline)
  draft.model = models[0]
  draft.threadId = 't'
  assert.notEqual(taskDraftKey(draft),baseline)
  draft.threadId = ''
  draft.workspaceType = 'worktree'
  draft.baseRef = 'topic'
  assert.notEqual(taskDraftKey(draft),baseline)
  draft.workspaceType = 'root'
  draft.baseRef = ''
  assert.equal(taskDraftKey(draft),baseline)
  const source = readFileSync(new URL('../entry/src/main/ets/pages/SettingsTaskEditor.ets', import.meta.url),'utf8')
  assert.match(source,/this\.onBack\(\(\) => \{ this\.back\(\)/)
  assert.match(source,/else if \(taskDraftKey\(this\.draft\) !== this\.originalKey\)/)
  assert.ok(source.indexOf('this.originalKey = taskDraftKey(this.draft)') > source.indexOf('if (project) this.selectProject(project)'))
})

test('one-time schedules use the device time zone, reject rollovers and guard availability', () => {
  const once = Object.assign(valid(),{scheduleType:'once',runAtLocal:'2096-02-29 19:30'})
  const key = taskDraftKey(once)
  assert.equal(validateTask(once,projects,threads,models),'')
  assert.throws(() => taskPayload(once,'cmd',{}))
  const payload = taskPayload(once,'cmd',{oneTimeSchedules:true})
  assert.deepEqual(payload.schedule,{type:'once',runAt:new Date(2096,1,29,19,30).toISOString()})
  const existing = {...payload,id:'existing',schedule:{type:'once',runAt:'2096-03-01T01:30:43.222Z'}}
  const edit = new TaskDraft(existing)
  assert.equal(taskChanges(edit,[existing]),'')
  assert.deepEqual(taskPayload(edit,'save',{}).schedule,existing.schedule)
  for (const bad of ['2096-02-30 19:30','2096-02-29 24:00','2020-01-01 00:00','wrong']) {
    once.runAtLocal = bad
    assert.notEqual(taskDraftKey(once),key)
    assert.match(validateTask(once,projects,threads,models),/时间/)
    assert.throws(() => taskPayload(once,'cmd',{oneTimeSchedules:true}))
  }
})
