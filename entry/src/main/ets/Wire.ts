export interface Pairing { origin: string; code: string }
export interface Session { origin: string; token: string; workspaceKey?: string; environmentId?: string }
export interface Environment {
  environmentId: string; label: string; serverVersion?: string; orchestrationProtocolVersion: number
  capabilities?: EnvironmentCapabilities
}
export interface EnvironmentCapabilities {
  fileAttachments?: FileAttachmentCapability
  threadStop?: boolean; threadPinning?: boolean; threadVisitedTracking?: boolean
  threadSnooze?: boolean; pullRequests?: boolean; issues?: boolean
}
interface FileAttachmentCapability { maxUploadBytes: number }
export interface Grant { access_token: string; token_type: string }
export interface Model { instanceId: string; model: string }
interface ProviderModel { slug: string; name: string; isLegacy?: boolean }
export interface CatalogCommand { name: string; description?: string }
export interface ProviderCatalog {
  instanceId: string; displayName?: string; enabled?: boolean; installed?: boolean; status: string
  models?: ProviderModel[]; slashCommands?: CatalogCommand[]
  supportedRuntimeModes?: string[]; showInteractionModeToggle?: boolean
}
export interface StudioCatalog {
  environment: Environment; providers: ProviderCatalog[]; pastedSecretFiles?: boolean
}
export interface Project { id: string; title: string; workspaceRoot?: string; defaultModelSelection?: Model; archivedAt?: string }
export interface ProjectCreate {
  type: string; commandId: string; projectId: string; title: string
  workspaceRoot: string; createWorkspaceRootIfMissing: boolean
}
export interface McpServer { name: string; signIn: string; unavailable?: string }
export interface McpGateway { enabled: boolean; servers: McpServer[] }
export interface Folder { name: string; fullPath: string }
export interface FolderListing { parentPath: string; entries: Folder[] }
export function projectCreate(projectId: string, commandId: string, path: string, title: string, createFolder: boolean = false): ProjectCreate {
  const workspaceRoot = path.trim().replace(/\/+$/, '') || '/'
  if (!path.trim().startsWith('/') || workspaceRoot === '/' || /[\u0000-\u001f]/.test(workspaceRoot)) {
    throw new Error('请输入 Mac 上现有目录的完整路径')
  }
  return { type: 'project.create', commandId, projectId, workspaceRoot, createWorkspaceRootIfMissing: createFolder,
    title: title.trim() || workspaceRoot.slice(workspaceRoot.lastIndexOf('/') + 1) }
}
interface McpRequest {
  _tag: string; id: string; tag: string; payload: Record<string, string>; headers: string[][]
}
export function mcpGatewayFrame(): string {
  const msg: McpRequest = { _tag: 'Request', id: '1', tag: 'mcpGateway.servers', payload: {}, headers: [] }
  return JSON.stringify(msg)
}
export function browseFrame(path: string): string {
  const msg: McpRequest = { _tag: 'Request', id: '1', tag: 'filesystem.browse',
    payload: { partialPath: path.endsWith('/') ? path : path + '/' }, headers: [] }
  return JSON.stringify(msg)
}
export interface Preview { id: string; text: string; updatedAt: string }
export interface Thread {
  id: string; projectId: string; title: string; status: string; updatedAt: string
  modelSelection: Model; latestVisibleMessage?: Preview; activeRunId?: string
  pendingRuntimeRequest?: PendingRequest; lastError?: string; deletedAt?: string; archivedAt?: string
  latestRunQuiet?: boolean; latestRunCompletedAt?: string; lastVisitedAt?: string
  blockedOnThreadWait?: boolean; lastErrorClass?: string; hasActionableProposedPlan?: boolean
  runningSubagentCount?: number; activityRunStatus?: string; pendingBackgroundTasks?: Object[]
  pendingGuestMessageCount?: number; latestRunStopRequested?: boolean; pinOrderKey?: string
  pinnedAt?: string; snoozedUntil?: string; settledAt?: string
  runtimeMode?: string; interactionMode?: string
  workflowRun?: WorkflowOrigin
}
export interface PendingRequest { id?: string; kind?: string; blocking?: boolean; createdAt?: string }
export interface WorkflowOrigin { environmentId: string; runId: string; workflow: string; step: string }
export interface WorkflowRun {
  runId: string; workflow: string; status: string; title: string; detail?: string; retired?: boolean
  parentRunId?: string; parentStep?: string; result?: Object; resumesAt?: string
}
export interface WorkflowStep {
  name: string; kind: string; status: string; attempts: number; detail?: string
  threadId?: string; environmentId?: string; said?: string; result?: Object; ahead?: number
}
export interface WorkflowSummary { name: string; version: number; triggers: string[] }
export interface WorkflowChoice { value: string; description?: string; requireReason?: boolean }
interface WorkflowQuestionData { body?: string }
export interface WorkflowQuestionBody { title?: string; choices?: string[]; choiceDetails?: WorkflowChoice[]; data?: WorkflowQuestionData }
export interface WorkflowQuestion { runId: string; name: string; askedAt: string; request: WorkflowQuestionBody }
export interface WorkflowSnapshot { workflows: WorkflowSummary[]; runs: WorkflowRun[]; questions: WorkflowQuestion[] }
export interface WorkflowDetail { run: WorkflowRun; steps: WorkflowStep[]; questions?: WorkflowQuestion[]; children?: WorkflowRun[] }
export interface WorkflowAction { runId: string; name?: string; choice?: string; reason?: string }
export function workflowChoices(question: WorkflowQuestion): WorkflowChoice[] {
  const choices = question.request?.choices
  if (!Array.isArray(choices)) return []
  const details = question.request?.choiceDetails
  return choices.filter((value: string) => typeof value === 'string' && !!value)
    .map((value: string) => {
      const detail = Array.isArray(details) ? details.find((row: WorkflowChoice) => row?.value === value) : undefined
      return {value:value,description:detail?.description,requireReason:detail?.requireReason === true}
    })
}
const workflowLabels: Record<string,string> = {
  running:'运行中', waiting:'等待', paused:'暂停', completed:'完成', stopped:'停止', skipped:'跳过',
  cancelled:'取消', failed:'失败', step:'步骤', wait:'等待条件', agent:'代理', ask:'提问', sleep:'定时等待', queue:'排队'
}
export function workflowLabel(value: string): string {
  return mapped(workflowLabels,value) ?? ('未知类型 · ' + value)
}
export interface Shell { projects: Project[]; threads: Thread[]; archivedThreads?: Thread[]; snapshotSequence?: number; eventLogId?: string }
export interface Message { type: string; messageId: string; text: string; streaming?: boolean; attachments?: PhotoInfo[] }
interface PlanStep { label?: string; title?: string; text?: string; step?: string; status?: string }
interface SearchResult { fileName?: string; line?: number; title?: string; url?: string; preview?: string; snippet?: string }
interface FileChange { path: string; oldPath?: string; operation: string }
interface WorkFailure { message?: string; code?: string }
interface WorkReference { threadId?: string; type?: string }
export interface InputOption { label: string; value?: string; description?: string }
export interface InputQuestion { id: string; header: string; question: string; options: InputOption[]
  multiSelect?: boolean; minSelections?: number; allowCustomAnswer?: boolean; required?: boolean }
export interface ApprovalOption { decision: string; label: string; warning?: string }
export interface SecretField { name: string; label: string; placeholder?: string; secret?: boolean; optional?: boolean }
export interface SecretAnswer { type: string; secret?: string; values?: Record<string,string> }
export interface SecretResponse { threadId: string; turnItemId: string; answer: SecretAnswer }
export interface RuntimeRequest { id: string; kind: string; status: string; responseCapability?: ResponseCapability }
interface ResponseCapability { type: string; supportsFeedback?: boolean; reason?: string }
interface WorkItem extends Message {
  id?: string; threadId?: string; status?: string; phase?: string; markdown?: string
  explanation?: string; steps?: PlanStep[]; message?: string; summary?: string; detail?: string
  fileName?: string; description?: string; prompt?: string; progress?: string; result?: string
  toolName?: string; input?: string; output?: Object; exitCode?: number; resultOmitted?: boolean
  textOmitted?: boolean; outputOmitted?: boolean; outputExpired?: boolean
  deferredWork?: DeferredWork
  reason?: string; title?: string; label?: string; targetThreadId?: string; childThreadId?: string; targetModel?: string
  toModel?: string; strategy?: string; source?: WorkReference; promptOmitted?: boolean
  requestId?: string; requestKind?: string; questions?: InputQuestion[]; options?: ApprovalOption[]
  secretStatus?: string; linkStatus?: string; feedbackStatus?: string; handoffStatus?: string
  additions?: number; deletions?: number; operation?: string; diffStr?: string; changes?: FileChange[]
  results?: SearchResult[]; pattern?: string; patterns?: string[]; files?: Object[]; filesOmitted?: boolean
  failure?: WorkFailure; beforeTokenCount?: number; afterTokenCount?: number
  fields?: SecretField[]; delivery?: string
}
interface DeferredWork { itemCount: number }
interface Row { item: WorkItem; sourceThreadId?: string; sourceItemId?: string; visibility?: string }
interface ProjectedMessage { id: string; threadId?: string; role: string; text?: string }
interface ProjectedRun { id: string; threadId: string; userMessageId: string; status: string; queuePosition?: number; queueHeld?: boolean }
interface Projection {
  visibleTurnItems: Row[]; thread?: Thread; messages?: ProjectedMessage[]; runtimeRequests?: RuntimeRequest[]
  runs?: ProjectedRun[]
}
export interface History {
  threadId?: string; items?: Row[]; projection?: Projection; hasMoreHistory?: boolean
  snapshotSequence?: number; eventLogId?: string
}
export interface TimelineEntry extends Message {
  key: string; heading: string; state: string; originThread: string; ownMessage: boolean
  itemId?: string; requestId?: string; questions?: InputQuestion[]; options?: ApprovalOption[]
  targetThreadId?: string; diff?: string
  secretFields?: SecretField[]; secretDelivery?: string
}
export function updateTimelineText(row: TimelineEntry,text: string,streaming: boolean): TimelineEntry {
  return {key:row.key,heading:row.heading,state:row.state,originThread:row.originThread,ownMessage:row.ownMessage,
    type:row.type,messageId:row.messageId,text:text,streaming:streaming,attachments:row.attachments,itemId:row.itemId,
    requestId:row.requestId,questions:row.questions,options:row.options,targetThreadId:row.targetThreadId,diff:row.diff,
    secretFields:row.secretFields,secretDelivery:row.secretDelivery}
}
export interface QueuedRun { id: string; position: number; text?: string; held: boolean }
export function queuedRuns(history: History, threadId: string): QueuedRun[] {
  const projection = history.projection
  if (projection?.thread?.id !== threadId) return []
  const messages = new Map<string,ProjectedMessage>()
  projection.messages?.forEach((message: ProjectedMessage) => {
    if (message.threadId === threadId && message.role === 'user') messages.set(message.id,message)
  })
  return (projection.runs ?? []).filter((run: ProjectedRun) => run.threadId === threadId && run.status === 'queued')
    .map((run: ProjectedRun): QueuedRun => ({
      id:run.id, position:run.queuePosition ?? Number.MAX_SAFE_INTEGER, held:run.queueHeld === true,
      text:messages.get(run.userMessageId)?.text
    })).sort((left: QueuedRun,right: QueuedRun) => left.position - right.position)
}
export function localUserMessages(history: History, threadId: string, lines: TimelineEntry[]): string[] {
  const ids = new Set(lines.filter((row: TimelineEntry) => row.ownMessage && row.type === 'user_message')
    .map((row: TimelineEntry) => row.messageId))
  if (history.projection?.thread?.id === threadId) {
    history.projection.messages?.forEach((message: ProjectedMessage) => {
      if (message.role === 'user' && message.threadId === threadId) ids.add(message.id)
    })
  }
  return Array.from(ids)
}
interface Mode { type: string; targetRunId?: string }
export interface Command {
  type: string; commandId: string; threadId: string; createdBy: string; creationSource: string
  messageId?: string; text?: string; attachments?: Object[]; dispatchMode?: Mode; deliveryIntent?: string
  explicitQueue?: boolean
  runId?: string; requestId?: string; decision?: string; answers?: Record<string,string|string[]>; feedback?: string
  projectId?: string; title?: string; modelSelection?: Model; runtimeMode?: string
  interactionMode?: string; branch?: string | null; worktreePath?: string | null
  snoozedUntil?: string; visitedAt?: string; opened?: boolean; reason?: string
}
export interface PhotoInfo { type: string; name: string; mimeType: string; sizeBytes: number; id?: string }
export interface Upload { relativeUrl: string; attachmentId: string }
interface UploadFrame { _tag: string; id: string; tag: string; payload: PhotoInfo; headers: string[][] }
export function uploadFrame(info: PhotoInfo): string {
  const f: UploadFrame = {_tag:'Request',id:'1',tag:'attachments.createUploadUrl',headers:[],payload:info}
  return JSON.stringify(f)
}
interface Frame { _tag: string; id: string; tag: string; payload: Command; headers: string[][] }
export interface Receipt { sequence?: number; relativeUrl?: string; attachmentId?: string; enabled?: boolean; servers?: McpServer[]; parentPath?: string; entries?: Folder[] }
interface Exit { _tag: string; value?: Receipt }
export interface Envelope { _tag: string; requestId?: string; exit?: Exit; values?: Object[] }

interface RpcRequest { _tag: string; id: string; tag: string; payload: Object; headers: string[][] }
interface RpcControl { _tag: string; requestId: string; interruptors?: number[] }
export function rpcFrame(tag: string, payload: Object): string {
  const message: RpcRequest = { _tag:'Request', id:'1', tag:tag, payload:payload, headers:[] }
  return JSON.stringify(message)
}
export function streamControl(tag: string): string {
  const message: RpcControl = { _tag:tag, requestId:'1' }
  if (tag === 'Interrupt') message.interruptors = []
  return JSON.stringify(message)
}

export function pairing(link: string): Pairing {
  const fields = link.trim().split('/pair#token=')
  if (fields.length !== 2 || !/^https:\/\/[a-zA-Z0-9.-]+(:[0-9]{1,5})?$/.test(fields[0])) {
    throw new Error('请粘贴完整的 HTTPS 配对链接')
  }
  const code = decodeURIComponent(fields[1].split('&')[0])
  if (!code || /\s/.test(code)) throw new Error('配对码为空或格式有误')
  return { origin: fields[0].toLowerCase(), code: code }
}
export function verifiedEnvironment(descriptor: Environment, expected?: string): Environment {
  if (!descriptor?.environmentId || descriptor.orchestrationProtocolVersion !== 2) {
    throw new Error('Studio 未提供兼容的协议版本')
  }
  if (expected && expected !== descriptor.environmentId) {
    throw new Error('Studio 环境身份已改变，请核对地址并重新配对')
  }
  return descriptor
}

export function exchange(code: string): string {
  return 'grant_type=urn:ietf:params:oauth:grant-type:token-exchange' +
    '&subject_token_type=urn:t3:params:oauth:token-type:environment-bootstrap' +
    '&requested_token_type=urn:ietf:params:oauth:token-type:access_token' +
    '&client_label=T3%20Pocket&client_device_type=mobile&client_os=HarmonyOS&subject_token=' +
    encodeURIComponent(code)
}
export const shellPath = '/api/orchestration/shell?omitIdleSubagents=1'
export function historyPath(id: string, bounded: boolean): string {
  return '/api/orchestration/threads/' + encodeURIComponent(id) + (bounded ? '/bounded' : '/transcript')
}
export function messages(h: History, id: string): Message[] {
  if ((h.threadId && h.threadId !== id) || (h.projection?.thread && h.projection.thread.id !== id)) throw new Error('会话不匹配')
  const rows = h.items || h.projection?.visibleTurnItems
  if (!Array.isArray(rows)) throw new Error('无法识别消息格式')
  return rows.map((r: Row) => r.item).filter((m: Message) =>
    (m.type === 'assistant_message' || m.type === 'user_message') && typeof m.text === 'string')
}
const headings: Record<string,string> = {
  notification:'通知', user_message:'', assistant_message:'', reasoning:'可见推理摘要',
  proposed_plan:'计划', todo_list:'步骤', user_input_request:'需要输入', file_change:'文件变更',
  command_execution:'命令执行', file_search:'文件搜索', web_search:'网页搜索', approval_request:'需要审批',
  checkpoint:'检查点', run_interrupt_request:'请求停止', run_interrupt_result:'停止结果',
  system_notice:'系统通知', error:'执行错误', compaction:'上下文压缩', handoff:'交接', fork:'会话分支',
  thread_created:'创建会话', secret_request:'需要安全输入', link_request:'需要连接',
  feedback_request:'需要反馈', handoff_request:'需要确认交接', subagent:'子工作', dynamic_tool:'工具调用'
}
const itemStates: Record<string,string> = {
  idle:'空闲', pending:'待开始', running:'进行中', waiting:'等待', completed:'完成',
  failed:'失败', cancelled:'取消', interrupted:'中止', in_progress:'进行中'
}
function mapped(labels: Record<string,string>, key: string): string | undefined {
  return Object.prototype.hasOwnProperty.call(labels,key) ? labels[key] : undefined
}
function clipped(value: string, max: number = 12000): string {
  return value.length > max ? value.slice(0,max) + '\n〔已截断〕' : value
}
function visibleWork(item: WorkItem): string {
  if (item.deferredWork) return '部分记录已折叠，请在 Studio 查看完整记录'
  if (item.textOmitted) return '正文暂未载入'
  switch (item.type) {
    case 'user_message':
    case 'assistant_message':
    case 'reasoning': return typeof item.text === 'string' ? item.text : ''
    case 'proposed_plan': return item.markdown || ''
    case 'todo_list':
      return (item.steps || []).map((s: PlanStep) =>
        '- ' + (s.step || s.label || s.title || s.text || '') +
        (s.status ? ' · ' + (mapped(itemStates,s.status) ?? s.status) : '')).join('\n') || item.explanation || ''
    case 'command_execution':
    case 'dynamic_tool': {
      const output = typeof item.output === 'string' ? item.output :
        item.output === undefined ? '' : JSON.stringify(item.output)
      return [item.description || item.toolName || '', item.type === 'command_execution' ? item.input || '' : '',
        item.outputExpired ? '结果已过期' : item.outputOmitted ? '输出暂未载入' :
        clipped(output),
        typeof item.exitCode === 'number' ? '退出码 ' + item.exitCode : ''].filter(Boolean).join('\n')
    }
    case 'subagent':
      return [item.promptOmitted ? '请求正文暂未载入' : item.prompt, item.progress,
        item.resultOmitted ? '结果暂未载入' : item.result].filter(Boolean).join('\n')
    case 'file_change':
      return [item.fileName, item.operation, item.additions === undefined ? '' : '+' + item.additions,
        item.deletions === undefined ? '' : '−' + item.deletions,
        ...(item.changes ?? []).map((change: FileChange) => change.operation + ' · ' +
          (change.oldPath ? change.oldPath + ' → ' : '') + change.path)].filter(Boolean).join('\n')
    case 'file_search':
    case 'web_search':
      return clipped([item.pattern || item.patterns?.join('、'),
        ...(item.results ?? []).map((row: SearchResult) => [row.fileName ?
          row.fileName + (row.line ? ':' + row.line : '') : row.title, row.url, row.preview || row.snippet].filter(Boolean).join(' · '))]
        .filter(Boolean).join('\n'))
    case 'approval_request': return [item.prompt, item.reason].filter(Boolean).join('\n')
    case 'user_input_request': return (item.questions || []).map((question: InputQuestion) => question.question).join('\n')
    case 'checkpoint':
      return item.filesOmitted ? '文件清单暂未载入' : (item.files?.length ?? 0) + ' 个文件'
    case 'error': return [item.failure?.message,item.failure?.code].filter(Boolean).join(' · ')
    case 'fork': return item.source?.threadId ? '来源会话 · ' + item.source.threadId : ''
    case 'thread_created': return item.targetModel || ''
    case 'secret_request': return [item.label,item.reason].filter(Boolean).join('\n')
    case 'link_request': return [item.label,item.reason].filter(Boolean).join('\n')
    case 'feedback_request': return '在 Studio 查看反馈预览及发送范围'
    case 'handoff_request': return item.label || '在 Studio 选择目标环境'
    case 'notification':
    case 'run_interrupt_request':
    case 'run_interrupt_result':
    case 'system_notice': return [item.title,item.message,item.detail].filter(Boolean).join('\n')
    case 'compaction':
      return [item.summary,item.beforeTokenCount === undefined || item.afterTokenCount === undefined ? '' :
        item.beforeTokenCount + ' → ' + item.afterTokenCount + ' tokens'].filter(Boolean).join('\n')
    case 'handoff': return [item.summary,item.toModel,item.strategy].filter(Boolean).join('\n')
    default: return ''
  }
}
export function timeline(h: History, id: string): TimelineEntry[] {
  if ((h.threadId && h.threadId !== id) || (h.projection?.thread && h.projection.thread.id !== id)) {
    throw new Error('会话不匹配')
  }
  const rows = h.items || h.projection?.visibleTurnItems
  if (!Array.isArray(rows)) throw new Error('无法识别会话记录')
  const result = new Map<string,TimelineEntry>()
  rows.forEach((row: Row, index: number) => {
    if (!row?.item || typeof row.item.type !== 'string') return
    const m = row.item
    const originThread = row.sourceThreadId || m.threadId || id
    if (originThread !== id && row.visibility !== 'inherited') return
    const key = JSON.stringify([originThread, row.sourceItemId || m.id || m.messageId || String(index)])
    const heading = mapped(headings,m.type) ?? ('此版本暂不支持的记录类型' +
      (/^[A-Za-z0-9_.-]{1,80}$/.test(m.type) ? ' · ' + m.type : ''))
    const phase = m.phase === 'commentary' ? '进展' :
      m.phase === 'partial_answer' ? '阶段答复' : m.phase === 'final_answer' ? '最终答复' : ''
    result.set(key, {
      key:key, type:m.type, heading:m.type === 'assistant_message' ? phase : heading,
      state:(m.secretStatus || m.linkStatus || m.feedbackStatus || m.handoffStatus || m.status || ''),
      messageId:m.messageId || '', itemId:m.id || row.sourceItemId, requestId:m.requestId,
      originThread:originThread, ownMessage:originThread === id && (!m.threadId || m.threadId === id) &&
        (!row.visibility || row.visibility === 'local'),
      text:visibleWork(m), streaming:m.streaming === true,
      options:m.type === 'approval_request' ? m.options : undefined,
      questions:m.type === 'user_input_request' ? m.questions : undefined,
      secretFields:m.type === 'secret_request' ? m.fields : undefined,
      secretDelivery:m.type === 'secret_request' ? m.delivery : undefined,
      targetThreadId:m.childThreadId || m.targetThreadId, diff:m.diffStr ? clipped(m.diffStr,24000) : undefined,
      attachments:Array.isArray(m.attachments) ? m.attachments : undefined
    })
  })
  return Array.from(result.values())
}
export function itemState(status: string): string {
  return mapped(itemStates,status) ?? mapped(workflowLabels,status) ?? status
}
export function secretReference(name: string,file: string): string {
  if (!/^[A-Za-z_][A-Za-z0-9_]{0,63}$/.test(name) ||
      !/^(?:\/|[A-Za-z]:[\\/])[^\u0000-\u001f`]+[\\/]secrets[\\/]files[\\/][0-9a-f]{32}$/.test(file)) {
    throw new Error('Studio 返回的秘密引用无效')
  }
  return name + ' (saved in `' + file + '`; read it inside commands and never print it)'
}
export function busy(t: Thread): boolean {
  return !!t.activeRunId || !!t.activityRunStatus ||
    ['queued','preparing','starting','running','waiting'].includes(t.status)
}
export function unread(t: Thread): boolean {
  if (!t.latestRunCompletedAt || !t.lastVisitedAt || t.latestRunQuiet ||
    ['cancelled','interrupted','rolled_back','failed'].includes(t.status)) return false
  return Date.parse(t.latestRunCompletedAt) > Date.parse(t.lastVisitedAt)
}
export function isApproval(kind: string): boolean {
  return ['approval','command','file-read','file-change','mcp-elicitation','permission'].includes(kind)
}
export type ThreadListStatus = 'connecting' | 'reconnecting' | 'offline' | 'approval' | 'input' | 'action' |
  'request' | 'preparing' | 'working' | 'waiting' | 'failed' | 'limited' | 'ready'
interface BackgroundTask { needsUserAction?: boolean }
export function listStatus(t: Thread, connection: string = ''): ThreadListStatus {
  const kind = t.pendingRuntimeRequest?.kind || ''
  if (isApproval(kind)) return 'approval'
  if (kind === 'user_input') return 'input'
  if (t.pendingRuntimeRequest || t.pendingBackgroundTasks?.some((task: Object) =>
    (task as BackgroundTask).needsUserAction === true)) return 'action'
  if (t.pendingGuestMessageCount) return 'request'
  if (connection === 'connecting' || connection === 'reconnecting' || connection === 'offline') return connection
  if (t.blockedOnThreadWait || t.status === 'waiting' || t.activityRunStatus === 'waiting') return 'waiting'
  if (t.status === 'preparing' || t.activityRunStatus === 'preparing') return 'preparing'
  if (busy(t) || t.runningSubagentCount || t.pendingBackgroundTasks?.length) return 'working'
  if (t.lastErrorClass === 'usage_limit' && t.status === 'failed') return 'limited'
  if (t.status === 'failed') return 'failed'
  return 'ready'
}
export function label(t: Thread, connection: string = ''): string {
  const list = listStatus(t,connection)
  const kind = t.pendingRuntimeRequest?.kind
  if (list === 'approval') return '待审批'
  if (kind === 'user_input') return '待回答'
  if (kind === 'secret') return '需要安全输入'
  if (kind === 'link') return '需要连接'
  if (kind === 'feedback') return '需要反馈'
  if (kind === 'handoff') return '待确认交接'
  if (list === 'action') return '需要行动'
  if (list === 'request') return '访客请求'
  if (list === 'connecting') return '正在连接'
  if (list === 'reconnecting') return '正在重连'
  if (list === 'offline') return '连接中断'
  if (list === 'waiting') return '正在等待'
  if (t.status === 'queued') return '排队中'
  if (t.status === 'preparing' || t.status === 'starting') return '正在准备'
  if (t.status === 'running' || t.activityRunStatus === 'running') return '运行中'
  if (t.runningSubagentCount || t.pendingBackgroundTasks?.length) return '后台工作'
  if (t.lastErrorClass === 'usage_limit') return '额度受限'
  if (t.status === 'failed') return '出错'
  if (t.status === 'completed') return unread(t) ? '已完成 · 未读' : t.latestRunQuiet ? '静默完成' : '已完成'
  if (t.status === 'cancelled') return '已取消'
  if (t.status === 'interrupted') return '已中止'
  if (t.status === 'rolled_back') return '已回滚'
  if (t.status === 'idle') return '空闲'
  return '状态未知'
}
export function rank(t: Thread): number {
  const state = listStatus(t)
  if (['approval','input','action','request','waiting'].includes(state)) return 0
  return state === 'working' || state === 'preparing' ? 1 : 2
}
export function visible(shell: Shell, project: string, search: string): Thread[] {
  const names = new Map<string,string>()
  shell.projects.forEach((p: Project) => { if (!p.archivedAt) names.set(p.id,p.title) })
  const word = search.trim().toLowerCase()
  return shell.threads.filter((t: Thread) => !t.deletedAt && !t.archivedAt && names.has(t.projectId) &&
    (!project || project === t.projectId) &&
    [t.title, names.get(t.projectId) || '', t.latestVisibleMessage?.text || ''].join(' ').toLowerCase().includes(word)
  ).sort((a: Thread,b: Thread) => rank(a)-rank(b) || Number(!!b.pinnedAt) - Number(!!a.pinnedAt) ||
    ((a.pinnedAt && b.pinnedAt) ? (a.pinOrderKey || '').localeCompare(b.pinOrderKey || '') : 0) ||
    b.updatedAt.localeCompare(a.updatedAt))
}
export function createThread(id: string, cmd: string, project: string, title: string, model: Model): Command {
  return {type:'thread.create',createdBy:'user',creationSource:'mobile',commandId:cmd,threadId:id,projectId:project,
    title:title,modelSelection:model,runtimeMode:'approval-required',interactionMode:'default',branch:null,worktreePath:null}
}
export function sendText(id: string, cmd: string, messageId: string, text: string, activeRunId: string = ''): Command {
  if (!text.trim()) throw new Error('请输入指令')
  const mode: Mode = activeRunId ? { type: 'steer_active', targetRunId: activeRunId } : { type: 'start_immediately' }
  return { type: 'message.dispatch', createdBy: 'user', creationSource: 'mobile', commandId: cmd, threadId: id,
    messageId, text, attachments: [], dispatchMode: mode, deliveryIntent: 'steer' }
}
export function queueText(id: string, cmd: string, messageId: string, text: string): Command {
  const command = sendText(id,cmd,messageId,text)
  command.dispatchMode = { type:'queue_after_active' }
  command.deliveryIntent = undefined
  command.explicitQueue = true
  return command
}
export function frame(c: Command): string {
  const f: Frame = {_tag:'Request',id:'1',tag:'orchestration.dispatchCommand',headers:[],payload:c}
  return JSON.stringify(f)
}
export function receipt(data: string): string {
  const r: Envelope = JSON.parse(data) as Envelope
  if (r._tag !== 'Exit' || r.requestId !== '1') return ''
  return r.exit?._tag === 'Success' && Number.isSafeInteger(r.exit.value?.sequence) &&
    (r.exit.value?.sequence ?? -1) >= 0 ? 'ok' : 'failed'
}
