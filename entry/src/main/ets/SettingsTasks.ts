import type { Model, Project, Thread } from './Wire'

export interface TaskSchedule {
  type: string
  everyMs?: number
  timeOfDay?: string
  weekdays?: number[]
  runAt?: string
}

export interface TaskWorkspace {
  type: string
  baseRef?: string
  startFromOrigin?: boolean
  worktreePath?: string
  branch?: string
}

export interface ScheduledEntry {
  id: string
  projectId: string
  title: string
  prompt: string
  enabled: boolean
  schedule: TaskSchedule
  threadId: string | null
  threadMode?: string
  modelSelection: Model
  workspaceStrategy: TaskWorkspace
  runtimeMode: string
  interactionMode: string
  updatedAt: string
  creationSource?: string
  sendMode?: string
  lastRunStatus?: string
  nextRunAt?: string
  gateScript?: string
  blockedByPolicy?: string
  lastRunQueued?: boolean
  lastRunInProgress?: boolean
}

export interface TaskSnapshot {
  tasks: ScheduledEntry[]
  timeZone?: string
}

export interface TaskGrants {
  scheduledTaskThreadModes?: boolean
  oneTimeSchedules?: boolean
  scheduledTaskSendMode?: boolean
}

export interface TaskInput {
  id?: string
  requireExisting?: boolean
  commandId: string
  projectId: string
  title: string
  prompt: string
  enabled: boolean
  schedule: TaskSchedule
  threadId?: string | null
  unbindThread?: boolean
  threadMode?: string
  workspaceStrategy: TaskWorkspace
  modelSelection: Model
  runtimeMode: string
  interactionMode: string
  creationSource?: string
}

export function localOnceTime(date: Date): string {
  if (!Number.isFinite(date.getTime())) return ''
  return String(date.getFullYear()) + '-' + String(date.getMonth() + 1).padStart(2, '0') + '-' +
    String(date.getDate()).padStart(2, '0') + ' ' + String(date.getHours()).padStart(2, '0') + ':' +
    String(date.getMinutes()).padStart(2, '0')
}

export class TaskDraft {
  original?: ScheduledEntry
  projectId: string = ''
  title: string = ''
  prompt: string = ''
  enabled: boolean = false
  scheduleType: string = 'interval'
  minutes: string = '60'
  timeOfDay: string = '09:00'
  runAtLocal: string = ''
  weekdays: number[] = []
  threadId: string = ''
  model?: Model
  workspaceType: string = 'root'
  baseRef: string = ''
  startFromOrigin: boolean = true

  constructor(task?: ScheduledEntry) {
    if (task) {
      this.original = task
      this.projectId = task.projectId
      this.title = task.title
      this.prompt = task.prompt
      this.enabled = task.enabled
      this.scheduleType = task.schedule.type
      if (task.schedule.runAt) this.runAtLocal = localOnceTime(new Date(task.schedule.runAt))
      this.minutes = String((task.schedule.everyMs ?? 3600000) / 60000)
      this.timeOfDay = task.schedule.timeOfDay ?? '09:00'
      this.weekdays = task.schedule.weekdays?.slice() ?? []
      this.threadId = task.threadId ?? ''
      this.model = task.modelSelection
      this.workspaceType = task.workspaceStrategy.type
      this.baseRef = task.workspaceStrategy.baseRef ?? ''
      this.startFromOrigin = task.workspaceStrategy.startFromOrigin === true
    }
  }
}

export function scheduledLabel(schedule: TaskSchedule): string {
  if (schedule.type === 'once') return '单次 · ' + (schedule.runAt || '')
  if (schedule.type === 'webhook') return 'Webhook'
  if (schedule.type === 'interval') return '每 ' + String((schedule.everyMs || 0) / 60000) + ' 分钟'
  const days = schedule.weekdays ?? []
  const labels = ['日','一','二','三','四','五','六']
  return (days.length && days.length < 7 ? '周' + days.map((day: number) => labels[day]).join('、') : '每天') +
    ' · ' + (schedule.timeOfDay || '')
}

export function taskStatus(task: ScheduledEntry): string {
  if (task.blockedByPolicy) return '受策略限制'
  if (!task.enabled) return '已暂停'
  if (task.lastRunInProgress) return '运行中'
  if (task.lastRunQueued) return '排队中'
  if (task.lastRunStatus === 'failed') return '上次失败'
  if (task.lastRunStatus === 'succeeded') return '上次成功'
  return '已启用'
}

export function taskChanges(draft: TaskDraft, tasks: ScheduledEntry[]): string {
  const original = draft.original
  if (!original) return ''
  const live = tasks.find((task: ScheduledEntry) => task.id === original.id)
  if (!live) return '此任务已被移除，请返回列表'
  if (live.updatedAt !== original.updatedAt || live.threadId !== original.threadId) {
    return '任务已在其他位置变化，请重新打开后编辑'
  }
  if (original.schedule.type !== 'interval' && original.schedule.type !== 'fixed_time' && original.schedule.type !== 'once') {
    return '此计划类型暂时只支持查看'
  }
  return ''
}

function onceInstant(draft: TaskDraft): string {
  if (!/^\d{4}-\d{2}-\d{2} [0-2]\d:[0-5]\d$/.test(draft.runAtLocal)) return ''
  const initial = draft.original?.schedule.runAt
  if (initial && localOnceTime(new Date(initial)) === draft.runAtLocal) return initial
  const value = new Date(draft.runAtLocal.replace(' ', 'T') + ':00')
  return localOnceTime(value) === draft.runAtLocal ? value.toISOString() : ''
}

export function validateTask(draft: TaskDraft, projects: Project[], threads: Thread[], models: Model[]): string {
  if (!draft.title.trim() || !draft.prompt.trim()) return '请输入任务名称和提示词'
  if (!projects.some((p: Project) => p.id === draft.projectId && !p.archivedAt)) return '请选择当前环境中的项目'
  if (draft.scheduleType === 'interval') {
    const minutes = Number(draft.minutes)
    if (!/^\d+$/.test(draft.minutes) || minutes < 1 || !Number.isSafeInteger(minutes * 60000)) {
      return '请输入至少 1 分钟的整数间隔'
    }
  } else if (draft.scheduleType === 'fixed_time') {
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(draft.timeOfDay)) return '时间应为 00:00 到 23:59'
  } else if (draft.scheduleType === 'once') {
    const instant = onceInstant(draft)
    if (!instant) return '请输入有效的本地时间，例如 2030-12-31 18:30'
    if (Date.parse(instant) <= Date.now()) return '单次执行时间应晚于现在'
  } else return '此计划类型暂时只支持查看'
  if (draft.workspaceType === 'worktree' && !draft.baseRef.trim()) return '请选择基准分支'
  if (draft.threadId) {
    if (!threads.some((t: Thread) => t.id === draft.threadId && t.projectId === draft.projectId && !t.archivedAt && !t.deletedAt)) {
      return '原目标会话不可用，请重新选择'
    }
  }
  if (!draft.model || !models.some((m: Model) => m.instanceId === draft.model?.instanceId && m.model === draft.model?.model)) {
    return '请选择可用的模型'
  }
  return ''
}

export function taskPayload(draft: TaskDraft, command: string, grants: TaskGrants): TaskInput {
  const task = draft.original
  const strategy: TaskWorkspace = draft.workspaceType === 'worktree' ?
    { type:'worktree', baseRef:draft.baseRef.trim(), startFromOrigin:draft.startFromOrigin } :
    { type:'root' }
  let schedule: TaskSchedule = draft.scheduleType === 'fixed_time' ?
    { type:'fixed_time', timeOfDay:draft.timeOfDay } : { type:'interval', everyMs:Number(draft.minutes) * 60000 }
  if (draft.scheduleType === 'once') {
    const instant = onceInstant(draft)
    if ((!grants.oneTimeSchedules && task?.schedule.type !== 'once') || !instant || Date.parse(instant) <= Date.now()) {
      throw new Error('请检查单次计划时间或当前环境的支持情况')
    }
    schedule = { type:'once', runAt:instant }
  }
  if (schedule.type === 'fixed_time' && draft.weekdays.length) schedule.weekdays = draft.weekdays
  const workspace = task && task.workspaceStrategy.type === draft.workspaceType &&
    (task.workspaceStrategy.baseRef ?? '') === draft.baseRef && draft.projectId === task.projectId &&
    !!task.workspaceStrategy.startFromOrigin === draft.startFromOrigin ? task.workspaceStrategy : strategy
  const input: TaskInput = {
    title:draft.title.trim(), prompt:draft.prompt.trim(), projectId:draft.projectId, enabled:draft.enabled,
    schedule:schedule, threadId:draft.threadId || null, modelSelection:draft.model!,
    workspaceStrategy:workspace, runtimeMode:task?.runtimeMode ?? 'approval-required',
    interactionMode:task?.interactionMode ?? 'default', commandId:command
  }
  if (task) {
    input.creationSource = task.creationSource
    input.id = task.id
    input.requireExisting = true
    if (task.threadId && !draft.threadId) input.unbindThread = true
  } else {
    input.creationSource = 'mobile'
  }
  if (grants.scheduledTaskThreadModes) {
    input.threadMode = draft.threadId ? (task?.threadMode === 'fresh_session' ? 'fresh_session' : 'continue') : 'new_thread'
  }
  return input
}

// Compare values rather than touch events. Text controls can emit a change while being mounted.
// An inactive time field, a temporary query and reopening a picker do not change the command.
export function taskDraftKey(draft: TaskDraft): string {
  const schedule = draft.scheduleType === 'once' ? draft.runAtLocal : draft.scheduleType === 'fixed_time' ?
    draft.timeOfDay + ':' + draft.weekdays.slice().sort((a: number,b: number) => a - b).join(',') : draft.minutes
  return JSON.stringify([
    draft.title, draft.prompt, draft.projectId, draft.threadId, draft.enabled,
    draft.scheduleType, schedule, draft.workspaceType, draft.baseRef, draft.startFromOrigin,
    draft.model?.instanceId || '', draft.model?.model || '', draft.model?.options ?? []
  ])
}
