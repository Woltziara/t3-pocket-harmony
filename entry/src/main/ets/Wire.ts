export interface Pairing { origin: string; code: string }
export interface Session { origin: string; token: string; workspaceKey?: string; environmentId?: string }
export interface Environment {
  environmentId: string; label: string; serverVersion?: string; orchestrationProtocolVersion: number
  capabilities?: EnvironmentCapabilities
}
export interface EnvironmentCapabilities {
  fileAttachments?: FileAttachmentCapability
  threadStop?: boolean; threadPinning?: boolean; threadVisitedTracking?: boolean
  sideChats?: boolean; threadSnooze?: boolean; pullRequests?: boolean; issues?: boolean
}
interface FileAttachmentCapability { maxUploadBytes: number }
export interface Grant { access_token: string; token_type: string }
export interface ModelOption { id: string; value: string | boolean }
export interface Model { instanceId: string; model: string; options?: ModelOption[] }
export interface ModelCaption { name: string; effort: string; speed: number }

const effortNames: Record<string,string> = {
  none:'无', minimal:'最低', low:'低', medium:'中', high:'高', xhigh:'极高', max:'最高', ultra:'超高'
}

export function optionLabel(choice: OptionChoice): string {
  const tiers: Record<string,string> = { standard:'标准', fast:'快速', priority:'快速', ultrafast:'极速' }
  return mapped(tiers,choice.id) ?? mapped(effortNames,choice.id) ?? choice.label
}

export function modelCaption(model?: Model): ModelCaption {
  const name = model?.model || 'Studio'
  const gpt = /^gpt-(\d+(?:\.\d+)?)(?:-(sol|astra))?$/i.exec(name)
  const family = gpt?.[2] || ''
  const display = gpt ? 'GPT-' + gpt[1] + (family ? ' ' + family[0].toUpperCase() + family.slice(1) : '') : name
  const options = Array.isArray(model?.options) ? model.options : []
  const effort = options.find((option: ModelOption) =>
    option.id === 'reasoningEffort' || option.id === 'thought_level' || option.id === 'effort')?.value
  const tier = options.find((option: ModelOption) => option.id === 'serviceTier')?.value
  const fast = options.some((option: ModelOption) => option.id === 'fastMode' && option.value === true)
  return {
    name:display, effort:typeof effort === 'string' ? mapped(effortNames,effort) ?? '' : '',
    speed:tier === 'ultrafast' ? 2 : tier === 'priority' || tier === 'fast' || (tier === undefined && fast) ? 1 : 0
  }
}
export interface OptionChoice { id: string; label: string; isDefault?: boolean }
export interface ModelControl {
  id: string; label: string; type: string; role?: string; options?: OptionChoice[]; defaultValue?: boolean
}
interface ModelCapabilities { optionDescriptors?: ModelControl[]; optionProfileId?: string }
interface ProviderModel {
  slug: string; name: string; isLegacy?: boolean; aliases?: string[]; capabilities?: ModelCapabilities
}

export function modelControls(providers: ProviderCatalog[], model?: Model): ModelControl[] {
  const provider = providers.find(p => p.instanceId === model?.instanceId)
  const entry = provider?.models?.find(m => m.slug === model?.model) ??
    provider?.models?.find(m => m.aliases?.includes(model?.model || ''))
  return entry?.capabilities?.optionDescriptors ?? []
}

export function selectModelOption(model: Model, id: string, value?: string | boolean): Model {
  const options = (model.options ?? []).filter(item => item.id !== id)
  if (value !== undefined) options.push({ id, value })
  return { instanceId: model.instanceId, model: model.model, options }
}

export function modelForSend(current: Model, next: Model | undefined, steer: boolean): Model | undefined {
  if (steer) return undefined
  return next ?? current
}
export interface CatalogCommand { name: string; description?: string }
interface ProviderAuth { status?: string; email?:string; label?:string }
interface UsageWindow {
  id: string; label: string; usedPercent: number; resetsAt?: string; windowDurationMins?:number; overageAllowed?:boolean
}
interface UsageLimits {
  checkedAt: string; windows: UsageWindow[]; zeroSpendCap?: boolean; needsUsageAccess?: boolean
  unavailable?: UsageUnavailable
}
interface UsageUnavailable { reason: string }
export interface LimitRow {
  title: string; label: string; remaining?: number; reset?: string; checkedAt: string; durationMinutes?:number; overage?:boolean
}
export function providerLimitRows(providers: ProviderCatalog[]): LimitRow[] {
  const result: LimitRow[] = []
  for (const provider of providers) {
    const limits = provider.usageLimits
    if (!limits || provider.enabled === false || !Array.isArray(limits.windows)) continue
    const title = provider.displayName || provider.instanceId
    for (const window of limits.windows) {
      if (!Number.isFinite(window.usedPercent) || window.usedPercent < 0 || window.usedPercent > 100) continue
      result.push({title:title,label:window.label,remaining:100-window.usedPercent,
        reset:window.resetsAt,checkedAt:limits.checkedAt,durationMinutes:window.windowDurationMins,overage:window.overageAllowed})
    }
    if (limits.needsUsageAccess || limits.zeroSpendCap || limits.unavailable?.reason === 'probeFailed') {
      result.push({title:title,checkedAt:limits.checkedAt,label:limits.needsUsageAccess ?
        '需在 Studio 允许读取该账号的限额' : limits.zeroSpendCap ? '月度消费上限为零' : '刷新失败，已有数据为上次记录'})
    }
  }
  return result
}

export interface ProviderCatalog {
  driver?:string
  usageLimits?: UsageLimits
  auth?: ProviderAuth; availability?: string
  instanceId: string; displayName?: string; enabled?: boolean; installed?: boolean; status: string
  models?: ProviderModel[]; slashCommands?: CatalogCommand[]
  supportedRuntimeModes?: string[]; showInteractionModeToggle?: boolean
}
export function nativeLimitAccounts(providers:ProviderCatalog[]):LimitAccount[] {
  const accounts:LimitAccount[] = []
  for (const provider of providers) {
    if (provider.enabled === false || provider.installed === false || !provider.usageLimits ||
      providerLimitRows([provider]).length === 0) continue
    accounts.push({id:provider.instanceId,driver:provider.displayName || provider.driver || provider.instanceId,
      email:provider.auth?.email,plan:provider.auth?.label,usageLimits:provider.usageLimits})
  }
  return accounts
}

export interface LimitAccount {
  id:string; driver:string; email?:string; plan?:string; models?:string[]; usageLimits:UsageLimits
}
interface QuotaAccount {
  id:string; label:string; windows:UsageWindow[]
}
export interface LimitSource {
  id:string; kind:string; label:string; checkedAt:string; accounts:LimitAccount[]
  quotaAccounts?:QuotaAccount[]; error?:string
}

export function mergeLimitAccounts(source:LimitSource): LimitSource {
  const accounts:LimitAccount[] = (source.accounts || []).slice()
  for (const quota of source.quotaAccounts || []) {
    if (!Array.isArray(quota.windows)) continue
    accounts.push({id:'quota:'+quota.id,driver:quota.label,
      usageLimits:{checkedAt:source.checkedAt,windows:quota.windows}})
  }
  return {id:source.id,kind:source.kind,label:source.label,checkedAt:source.checkedAt,
    accounts:accounts,error:source.error}
}
export interface StudioCatalog {
  usageLimitSources?:LimitSource[]
  environment: Environment; providers: ProviderCatalog[]; pastedSecretFiles?: boolean
}
interface ProjectOrigin { canonicalKey: string }
interface ProjectRepository { canonicalKey: string; rootPath?: string; origin?: ProjectOrigin | null }
export interface Project { repositoryIdentity?: ProjectRepository | null; id: string; title: string; workspaceRoot?: string; defaultModelSelection?: Model; archivedAt?: string }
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
interface ThreadLineage {
  parentThreadId?: string; relationshipToParent?: string; sideChat?: boolean; workflowStep?: boolean
}
export interface MessageMatch { threadId: string; messageId?: string; snippet: string; projectId?: string; source?: string }
export interface ThreadSearchResponse { matches: MessageMatch[]; threads?: Thread[] }
export interface ThreadSearchInput { query: string; limit: number }
export interface GroupIcon { kind:string; emoji?:string; name?:string; text?:string; color?:string }
export interface ThreadGroup { id: string; name: string; icon?: GroupIcon }
interface WatchSummary {
  title?:string; state?:string; mergeability?:string; reviewDecision?:string; checksState?:string; isDraft?:boolean
}
export interface BackgroundPull {
  projectId?:string; host:string; repository:string; number:number; watch?:Object; snapshot?:WatchSummary; source?:string
}
export function watchKey(item:BackgroundPull):string {
  return 'pull-request-watch:'+item.host.toLowerCase()+'/'+item.repository.toLowerCase()+'#'+item.number
}
export function watchRank(item:BackgroundPull):number {
  const info=item.snapshot
  if (!info) return 7
  if (info.state!=='open') return 6
  if (info.mergeability==='conflicting') return 0
  if (info.reviewDecision==='changes-requested') return 1
  if (info.checksState==='failing') return 2
  if (info.isDraft) return 3
  if (info.checksState==='passing' && info.reviewDecision==='approved') return 5
  return 4
}
export function activeWatches(items:BackgroundPull[]):BackgroundPull[] {
  return items.filter((item:BackgroundPull) => !!item?.watch && item.source!=='stack-dismissed' &&
    !!item.host && !!item.repository && Number.isSafeInteger(item.number) && item.number>0)
    .sort((left:BackgroundPull,right:BackgroundPull) => watchRank(left)-watchRank(right))
}
export interface PendingWork {
  taskId:string; kind:string; sourceThreadId?:string; childThreadId?:string; parentTaskId?:string
  description?:string; command?:string; needsUserAction?:boolean; runId?:string; itemId?:string
}
export interface GuestMessageState { status:string }
export interface LinkedOrigin { environmentId:string; threadId:string; title?:string; label?:string; state?:string }
export interface TransferStatus { environmentId:string; threadId?:string; label:string; state:string; handoffId:string; lastError?:string }
export interface ShareState { id:string; expiresAt:string; guestName?:string; messages:GuestMessageState[] }
export function validGroupName(value:string):boolean {
  return !!value.trim() && value.trim().length <= 80 && !/[\x00-\x1F\x7F-\x9F]/.test(value)
}
export function threadTree(root:string, rows:Thread[]):Thread[] {
  const byParent = new Map<string,Thread[]>()
  for (const t of rows) {
    const parent = t.lineage?.parentThreadId
    if (!parent || t.deletedAt || t.archivedAt || t.lineage?.relationshipToParent !== 'subagent') continue
    const prior = byParent.get(parent) || []
    prior.push(t)
    byParent.set(parent,prior)
  }
  const seen = new Set<string>([root])
  const result:Thread[] = []
  const stack = (byParent.get(root) || []).slice().reverse()
  while (stack.length) {
    const next = stack.pop()!
    if (seen.has(next.id)) continue
    seen.add(next.id)
    result.push(next)
    const children = byParent.get(next.id) || []
    for (let i = children.length-1; i>=0; i--) stack.push(children[i])
  }
  return result
}

export interface Thread {
  delegatedFrom?:LinkedOrigin; movedFrom?:LinkedOrigin; handoff?:TransferStatus
  branch?:string | null; guestShare?:ShareState | null
  pullRequests?: Object[]
  group?: ThreadGroup | null; createdAt?: string; activeOrderKey?: string; activeOrderAt?: string
  settledOverride?: string; unsettledAt?: string; snoozedAt?: string
  hasPendingApprovals?: boolean; hasPendingUserInput?: boolean; pendingUserInputAt?: string
  pendingSubagentRequest?: Object
  id: string; projectId: string; title: string; status: string; updatedAt: string
  worktreePath?: string; lineage?: ThreadLineage; latestRunId?: string; activeProviderThreadId?: string; historyOrigin?: string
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
  startedAt?:string; endedAt?:string | null
  runId: string; workflow: string; status: string; title: string; detail?: string; retired?: boolean
  parentRunId?: string; parentStep?: string; result?: Object; resumesAt?: string
}
export interface WorkflowStep {
  startedAt?:string; endedAt?:string | null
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
export interface Message { type: string; messageId: string; text: string; createdAt?: string; updatedAt?: string; streaming?: boolean; attachments?: PhotoInfo[] }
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
  id?: string; threadId?: string; runId?: string; status?: string; phase?: string; markdown?: string
  explanation?: string; steps?: PlanStep[]; message?: string; summary?: string; detail?: string
  startedAt?: string; completedAt?: string
  providerInstanceId?: string; driver?: string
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
interface ProjectedGuest { text: string }
interface ProjectedMessageContext { guest?: ProjectedGuest }
interface ProjectedMessage {
  id: string; threadId?: string; role: string; text?: string; context?: ProjectedMessageContext
  delegatedCompletion?: Object; notification?: Object
}
interface ProjectedRun { activeAttemptId?: string; modelSelection?: Model; providerThreadId?: string; id: string; threadId: string; userMessageId: string; status: string; ordinal?: number; queuePosition?: number; queueHeld?: boolean; startedAt?: string; completedAt?: string }
interface SessionCapabilities { supportsProviderSwitchingViaHandoff?: boolean; supportsRuntimeModeSwitchInSession?: boolean }
interface TurnCapabilities {
  supportsActiveSteering?: boolean; supportsInterrupt?: boolean; supportsSteeringByInterruptRestart?: boolean
}
interface ProviderTurn { runAttemptId: string; status: string }
interface ProviderCapabilities { sessions?: SessionCapabilities; turns?: TurnCapabilities }
interface ProviderSession { id: string; status: string; capabilities?: ProviderCapabilities }
interface ProviderThread { id: string; appThreadId: string; providerSessionId?: string }
interface Projection {
  providerSessions?: ProviderSession[]; providerThreads?: ProviderThread[]; providerTurns?: ProviderTurn[]
  visibleTurnItems: Row[]; thread?: Thread; messages?: ProjectedMessage[]; runtimeRequests?: RuntimeRequest[]
  runs?: ProjectedRun[]
}
export interface History {
  kind?:string; historyCursor?:string; latestLocalTurnNumber?:number
  threadId?: string; items?: Row[]; projection?: Projection; hasMoreHistory?: boolean
  snapshotSequence?: number; eventLogId?: string
}
function activeRun(projection: Projection, id: string): ProjectedRun | undefined {
  const runs = projection.runs ?? []
  for (let i = runs.length - 1; i >= 0; i--) {
    const run = runs[i]
    if (run.threadId === id && ['preparing','starting','running'].includes(run.status)) return run
  }
  return undefined
}

function providerSession(history: History, id: string): ProviderSession | undefined {
  const projection = history.projection
  const thread = projection?.thread
  if (!projection || !thread || thread.id !== id) return undefined
  const active = activeRun(projection,id)
  const providerId = active?.providerThreadId ?? thread.activeProviderThreadId
  const providers = (projection.providerThreads ?? []).filter(row => row.appThreadId === id)
  const provider = providers.find(row => row.id === providerId) ?? providers.find(row => !!row.providerSessionId)
  const sessions = projection.providerSessions ?? []
  return provider?.providerSessionId
    ? sessions.find(row => row.id === provider.providerSessionId)
    : sessions.slice().reverse().find(row => row.status !== 'stopped' && row.status !== 'error')
}

export function steerableRun(history: History, id: string): string {
  const projection = history.projection
  const thread = projection?.thread
  if (!projection || thread?.id !== id || thread.latestRunStopRequested) return ''
  const run = activeRun(projection,id)
  if (!run || (thread.activeRunId && run.id !== thread.activeRunId)) return ''
  const turns = providerSession(history,id)?.capabilities?.turns
  const supported = turns?.supportsActiveSteering || (turns?.supportsInterrupt && turns.supportsSteeringByInterruptRestart)
  if (run.status === 'preparing' || run.status === 'starting') return !turns || supported ? run.id : ''
  if (run.status !== 'running' || !supported || !run.activeAttemptId) return ''
  return projection.providerTurns?.some(turn => turn.status === 'running' && turn.runAttemptId === run.activeAttemptId)
    ? run.id : ''
}

export interface UsageBucket {
  day: string; hourStart?: string; provider: string; model: string; costUsd: number; unpricedRecords: number
  totals: { uncachedInputTokens: number; cachedInputTokens: number; cacheCreationTokens: number; outputTokens: number }
}
export interface TranscriptSource {
  status:string; refreshing?:boolean; scannedFiles?:number; skippedFiles?:number; malformedRecords?:number
  distinctSessions?:number; fingerprint?: UsageFingerprint
}
interface UsageFingerprint { provider:string; hostId:string }
export interface UsageSummary {
  contractVersion: number; sinceDay: string; untilDay: string; timeZone: string
  buckets: UsageBucket[]; sources: TranscriptSource[]; accessRequests?: Object[]
}
export interface UsageRow {
  name: string; tokens: number; cost: number; incomplete: boolean
}
export function usageRows(summary: UsageSummary): UsageRow[] {
  if (summary.contractVersion < 4 || summary.contractVersion > 6 ||
      !Array.isArray(summary.buckets) || !Array.isArray(summary.sources)) {
    throw new Error('当前 Studio 的用量格式不受支持')
  }
  const models = new Map<string,UsageRow>()
  for (const bucket of summary.buckets) {
    const totals = bucket.totals
    const tokens = totals.uncachedInputTokens + totals.cachedInputTokens + totals.cacheCreationTokens + totals.outputTokens
    if (!Number.isSafeInteger(tokens) || tokens < 0 || !Number.isFinite(bucket.costUsd)) {
      throw new Error('用量数据不完整')
    }
    const name = bucket.provider + ' · ' + bucket.model
    const row = models.get(name) ?? {name:name,tokens:0,cost:0,incomplete:false}
    row.tokens += tokens
    row.cost += bucket.costUsd
    row.incomplete = row.incomplete || bucket.unpricedRecords > 0
    models.set(name,row)
  }
  return Array.from(models.values()).sort((a,b) => b.tokens - a.tokens)
}

export function composerLayout(width: number, draftWidth: number, draftHeight: number, multiline: boolean,
  attachment: boolean = false): number[] {
  // Reserve the same slots when expanded so widening the editor cannot trigger a collapse loop.
  const slot = Math.max(0,width - 4 * 44 - (attachment ? 34 : 0))
  const expanded = multiline || (draftWidth > 0 && draftWidth > slot - 8)
  const editorHeight = expanded ? Math.min(100,Math.max(36,draftHeight + 12)) : 44
  return [expanded ? 1 : 0, expanded ? width - 16 : slot, editorHeight, expanded ? editorHeight + 52 : 44]
}

export function allowsLivePermissions(history: History, id: string): boolean {
  return providerSession(history,id)?.capabilities?.sessions?.supportsRuntimeModeSwitchInSession === true
}

export function allowsProviderSwitch(history: History, id: string): boolean {
  const projection = history.projection
  const thread = projection?.thread
  if (!projection || !thread || thread.id !== id) return false
  const session = providerSession(history,id)
  if (session) return session.capabilities?.sessions?.supportsProviderSwitchingViaHandoff === true
  if (thread.activeRunId || activeRun(projection,id)) return false
  const providers = (projection.providerThreads ?? []).filter(row => row.appThreadId === id)
  return thread.historyOrigin === 'v1_import' || (!thread.latestRunId && !projection.runs?.length) ||
    providers.some(row => row.id === thread.activeProviderThreadId)
}

// ThreadFeed and CollapsibleUserMessageBody measure the rendered Markdown, not character count.
export const USER_FOLD_HEIGHT = 176
export function canFoldBody(height: number): boolean {
  return Number.isFinite(height) && height >= USER_FOLD_HEIGHT * 2
}
export function messageTime(m: Message): string {
  const value = m.type === 'user_message' ? m.createdAt : m.updatedAt || m.createdAt
  if (!value || !Number.isFinite(Date.parse(value))) return ''
  const d = new Date(value)
  return ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2)
}

export interface EmbeddedTool { attachmentId:string; server:string; tool:string; resourceUri:string }
interface ResultBlock { text?:Object; structuredContent?:Object; content?:Object; t3McpApp?:EmbeddedTool }

export function toolReference(output:Object|undefined,toolName:string,depth:number=0):EmbeddedTool | undefined {
  if (!output || depth>6 || !toolName || toolName.length>1024) return undefined
  if (typeof output==='string') {
    if (output.length>131072 || !/^[\s]*[\[{]/.test(output)) return undefined
    try { return toolReference(JSON.parse(output) as Object,toolName,depth+1) }
    catch (e) { return undefined }
  }
  if (Array.isArray(output)) {
    for (const block of (output as ResultBlock[]).slice(0,64)) {
      if (!block?.text) continue
      const text = block.text as ResultBlock
      const result = toolReference(text.text ?? block.text,toolName,depth+1)
      if (result) return result
    }
    return undefined
  }
  const value=output as ResultBlock
  const inner=value.structuredContent ?? value.content
  if (inner!==undefined) return toolReference(inner,toolName,depth+1)
  const app=value.t3McpApp
  if (!app || typeof app.resourceUri!=='string' || !app.resourceUri.startsWith('ui://') || app.resourceUri.length>4096) return undefined
  if (![app.attachmentId,app.server,app.tool].every((word:string)=>typeof word==='string' && !!word.trim() && word.length<=256)) return undefined
  const clean=app.server.replace(/[^a-zA-Z0-9_-]/g,'_')
  const server=app.server.startsWith('claude.ai ') ? clean.replace(/_+/g,'_').replace(/^_|_$/g,'') : clean
  const alias='mcp__'+server+'__'+app.tool.replace(/[^a-zA-Z0-9_-]/g,'_')
  if (toolName!==app.server+'.'+app.tool && toolName!==alias) return undefined
  return {attachmentId:app.attachmentId,server:app.server,tool:app.tool,resourceUri:app.resourceUri}
}

export interface TimelineEntry extends Message {
  sourceItemId?:string
  embeddedTool?:EmbeddedTool
  key: string; heading: string; state: string; originThread: string; ownMessage: boolean
  itemId?: string; requestId?: string; questions?: InputQuestion[]; options?: ApprovalOption[]
  targetThreadId?: string; diff?: string
  activity?: TimelineEntry[]; exitCode?: number; toolLabel?: string; runId?: string
  startedAt?: string; completedAt?: string
  icon?: string; settled?: boolean; duration?: string; forkable?: boolean
  secretFields?: SecretField[]; secretDelivery?: string
}
export function updateTimelineText(row: TimelineEntry,text: string,streaming: boolean): TimelineEntry {
  return {key:row.key,heading:row.heading,state:row.state,originThread:row.originThread,ownMessage:row.ownMessage,sourceItemId:row.sourceItemId,
    type:row.type,messageId:row.messageId,text:text,createdAt:row.createdAt,updatedAt:row.updatedAt,streaming:streaming,forkable:row.forkable,attachments:row.attachments,itemId:row.itemId,runId:row.runId,
    requestId:row.requestId,questions:row.questions,options:row.options,targetThreadId:row.targetThreadId,diff:row.diff,
    secretFields:row.secretFields,secretDelivery:row.secretDelivery}
}
export interface QueuedRun { guest?: boolean; modelSelection?: Model; id: string; position: number; text?: string; held: boolean }
export function queuedRuns(history: History, threadId: string): QueuedRun[] {
  const projection = history.projection
  if (projection?.thread?.id !== threadId) return []
  const messages = new Map<string,ProjectedMessage>()
  projection.messages?.forEach((message: ProjectedMessage) => {
    if (message.threadId === threadId && message.role === 'user') messages.set(message.id,message)
  })
  const runs = (projection.runs ?? []).filter((run: ProjectedRun) => {
    const message = messages.get(run.userMessageId)
    return run.threadId === threadId && run.status === 'queued' &&
      message?.delegatedCompletion === undefined && message?.notification === undefined
  })
  runs.sort((left: ProjectedRun, right: ProjectedRun) => {
    const a = left.ordinal ?? Number.MAX_SAFE_INTEGER
    const b = right.ordinal ?? Number.MAX_SAFE_INTEGER
    return (left.queuePosition ?? a) - (right.queuePosition ?? b) || a - b
  })
  return runs.map((run: ProjectedRun): QueuedRun => {
    const message = messages.get(run.userMessageId)
    const guest = message?.context?.guest
    const queued: QueuedRun = {
      id:run.id, position:run.queuePosition ?? run.ordinal ?? Number.MAX_SAFE_INTEGER, held:run.queueHeld === true,
      text:guest?.text ?? message?.text
    }
    if (guest !== undefined) queued.guest = true
    if (run.modelSelection) queued.modelSelection = run.modelSelection
    return queued
  })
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
interface Mode { type: string; targetRunId?: string; runId?: string }
export interface Command {
  type: string; commandId: string; threadId: string; createdBy: string; creationSource: string
  messageId?: string; text?: string; attachments?: Object[]; dispatchMode?: Mode; deliveryIntent?: string
  explicitQueue?: boolean
  runId?: string; beforeRunId?: string | null; requestId?: string; decision?: string; answers?: Record<string,string|string[]>; feedback?: string
  projectId?: string; title?: string; modelSelection?: Model; runtimeMode?: string
  interactionMode?: string; branch?: string | null; worktreePath?: string | null
  expectedWorktreePath?:string | null; expectedBranch?:string | null; group?: ThreadGroup | null; expectedGroup?:ThreadGroup | null; shareId?:string
  snoozedUntil?: string; visitedAt?: string; opened?: boolean; reason?: string
}
export interface PhotoInfo { type: string; name: string; mimeType: string; sizeBytes: number; id?: string }
export interface Upload { relativeUrl: string; attachmentId: string }
interface UploadFrame { _tag: string; id: string; tag: string; payload: PhotoInfo; headers: string[][] }
export function uploadFrame(info: PhotoInfo): string {
  const f: UploadFrame = {_tag:'Request',id:'1',tag:'attachments.createUploadUrl',headers:[],payload:info}
  return JSON.stringify(f)
}
interface Frame { _tag: string; id: string; tag: string; payload: Command | ThreadFork; headers: string[][] }
export interface Receipt { sequence?: number; relativeUrl?: string; attachmentId?: string; enabled?: boolean; servers?: McpServer[]; parentPath?: string; entries?: Folder[] }
interface ReadFailure {
  _tag?: string; reason?: string; requiredScope?: string; requiredPermission?: string
}
interface ReadCause { _tag?: string; error?: ReadFailure; cause?: ReadCause; reasons?: ReadCause[] }
interface Exit { _tag: string; value?: Receipt; cause?: ReadCause | ReadCause[] }

// Only expose known reason codes. Server messages may contain local paths or provider data.
export function readFailure(reply: Envelope): string {
  const cause = reply.exit?.cause
  const first: ReadCause | undefined = Array.isArray(cause) ? cause[0] : cause
  const error = first?.error ?? first?.reasons?.[0]?.error ?? first?.cause?.error
  if (error?._tag === 'EnvironmentAuthorizationError') {
    const permission = error.requiredPermission ?? error.requiredScope
    if (permission === 'diagnostics:read') return 'usageDenied'
    if (permission === 'filesystem:read') return 'filesDenied'
    return 'permissionDenied'
  }
  if (error?._tag === 'UsageReadError') return error.reason === 'invalidWindow' ? 'window' : 'scan'
  if (error?._tag === 'ProjectListEntriesError') return 'directory'
  return 'rejected'
}

export function readFailureText(status: string): string {
  switch (status) {
    case 'usageDenied': return '此连接未授权用量读取。请使用 Studio 带 diagnostics:read 的配对码更新连接。'
    case 'filesDenied': return '此连接未授权文件读取。请使用 Studio 带 filesystem:read 的配对码更新连接。'
    case 'permissionDenied': return '当前配对没有此项读取权限'
    case 'window': return 'Studio 不接受所选日期或设备时区'
    case 'scan': return 'Studio 扫描用量记录失败，请稍后刷新'
    case 'directory': return 'Studio 无法打开项目目录，请检查项目路径'
    case 'timeout': return 'Studio 响应超时，请刷新'
    case 'protocol': return '无法解析 Studio 的回复'
    case 'rejected': return 'Studio 拒绝了读取请求'
    default: return '与 Studio 的连接中断，请重试'
  }
}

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
export const fullShellPath = '/api/orchestration/shell'
export const shellPath = fullShellPath + '?omitIdleSubagents=1'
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
      return item.status === 'running' ? item.progress || item.result || '' :
        item.result || item.progress || (item.resultOmitted ? '结果暂未载入' : '')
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
export function providerIcon(model: string, provider: string = ''): string {
  if (/antigravity/i.test(provider) || /^gemini-/.test(model)) return 'antigravity'
  if (/codex/i.test(provider) || /^gpt-/.test(model)) return 'codex'
  if (/claude/i.test(provider) || /^claude-/.test(model)) return 'claude'
  return ''
}

function workIcon(item: WorkItem): string {
  if (item.type === 'subagent') return providerIcon('',item.driver || item.providerInstanceId) || 'agent'
  if (item.type === 'command_execution') return 'terminal'
  if (item.type === 'file_change') return 'file'
  if (item.type === 'web_search' || /browser/i.test(item.toolName || '')) return 'browser'
  if (item.type === 'dynamic_tool') return 'server'
  if (item.type === 'reasoning') return 'agent'
  return ''
}

function workLabel(item: WorkItem): string | undefined {
  if (item.type === 'subagent') return item.title?.trim().replace(/^Subagent:\s*/i,'')
  if (item.type === 'dynamic_tool') {
    const name = item.toolName || ''
    if (/browser/i.test(name)) return '浏览器'
    if (/^t3-code\./i.test(name)) return 'T3 Code · ' + name.split('.').pop()
    return name
  }
  if (item.type === 'file_change') {
    const files = item.changes ?? []
    if (files.length > 1) return '变更 ' + files.length + ' 个文件'
    const path = files[0]?.path || item.fileName || ''
    const name = path.split(/[\\/]/).pop() || ''
    const operation = files[0]?.operation || item.operation
    const label = ['add','added','create'].includes(operation || '') ? '新增' :
      ['delete','deleted'].includes(operation || '') ? '删除' : '修改'
    return name ? label + ' ' + name : undefined
  }
  if (item.type === 'command_execution') {
    const command = item.input?.trim().match(/^(?:[\w./-]+\/)?([a-zA-Z][\w.-]*)(?:\s|$)/)
    if (command && !['sh','zsh','bash','env','cd','set'].includes(command[1])) return '运行 ' + command[1]
  }
  return undefined
}

export function elapsedLabel(start: string, finish: string, now: number): string {
  const begin = Date.parse(start)
  const end = finish ? Date.parse(finish) : now
  if (!Number.isFinite(begin) || !Number.isFinite(end) || end < begin) return ''
  const seconds = Math.floor((end - begin) / 1000)
  const minutes = Math.floor(seconds / 60)
  return (minutes ? minutes + ' 分 ' : '') + seconds % 60 + ' 秒'
}

export function timeline(h: History, id: string): TimelineEntry[] {
  if ((h.threadId && h.threadId !== id) || (h.projection?.thread && h.projection.thread.id !== id)) {
    throw new Error('会话不匹配')
  }
  const rows = h.items || h.projection?.visibleTurnItems
  if (!Array.isArray(rows)) throw new Error('无法识别会话记录')
  const durations = new Map<string,string>()
  const forkable = new Set<string>()
  for (const run of h.projection?.runs ?? []) {
    if (run.threadId === id && ['waiting','completed','interrupted','failed','cancelled'].includes(run.status)) {
      forkable.add(run.id)
    }
    if (run.threadId === id && run.startedAt && run.completedAt) {
      durations.set(run.id,elapsedLabel(run.startedAt,run.completedAt,0))
    }
  }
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
      key:key, createdAt:m.createdAt, updatedAt:m.updatedAt, runId:m.runId, duration:durations.get(m.runId || ''), type:m.type, heading:m.type === 'assistant_message' ? phase : heading,
      state:(m.secretStatus || m.linkStatus || m.feedbackStatus || m.handoffStatus || m.status || ''),
      messageId:m.messageId || '', itemId:m.id || row.sourceItemId, requestId:m.requestId,
      originThread:originThread, sourceItemId:row.sourceItemId, ownMessage:originThread === id && (!m.threadId || m.threadId === id) &&
        (!row.visibility || row.visibility === 'local'),
      text:visibleWork(m), streaming:m.streaming === true,
      forkable:m.type === 'assistant_message' && m.status === 'completed' && !m.streaming &&
        originThread === id && forkable.has(m.runId || ''),
      exitCode:m.type === 'command_execution' ? m.exitCode : undefined,
      embeddedTool:m.type==='dynamic_tool' ? toolReference(m.output,m.toolName || '') : undefined,
      toolLabel:workLabel(m), icon:workIcon(m), startedAt:m.startedAt, completedAt:m.completedAt,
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
// Keep the protocol timeline intact. Only adjacent, non-interactive tool records share a display row.
export function groupActivity(lines: TimelineEntry[]): TimelineEntry[] {
  const rows: TimelineEntry[] = []
  const settled = new Set<string>()
  const groups = new Map<string,TimelineEntry>()
  for (const line of lines) {
    if (line.runId && line.type === 'assistant_message' && line.heading === '最终答复' &&
        !line.streaming && line.state === 'completed') settled.add(line.runId)
  }
  for (const line of lines) {
    const done = !!line.runId && settled.has(line.runId)
    if (done && line.type === 'checkpoint' && line.text === '0 个文件') continue
    const tool = ['reasoning','command_execution','dynamic_tool','file_search','web_search','file_change'].includes(line.type)
    if (!tool || line.attachments?.length || line.targetThreadId || line.requestId) {
      rows.push(line)
      continue
    }
    const groupId = JSON.stringify([line.originThread,line.ownMessage,line.runId])
    const last = done ? groups.get(groupId) : rows[rows.length - 1]
    if (last?.activity && last.originThread === line.originThread && last.ownMessage === line.ownMessage &&
        last.runId === line.runId) {
      last.activity.push(line)
    } else {
      const group: TimelineEntry = {
        key:line.key, type:'activity', heading:'', state:'', text:'', messageId:'',
        originThread:line.originThread, ownMessage:line.ownMessage, runId:line.runId, activity:[line],
        settled:done, duration:line.duration
      }
      rows.push(group)
      if (done) groups.set(groupId,group)
    }
  }
  return rows
}

export function latestSummary(items: TimelineEntry[]): string {
  for (let index = items.length - 1; index >= 0; index--) {
    const item = items[index]
    if (item.type !== 'reasoning' || !item.text.trim()) continue
    const paragraphs = item.text.trim().split(/\r?\n\s*\r?\n/)
    return paragraphs[paragraphs.length - 1]
  }
  return ''
}

export function activityLabel(items: TimelineEntry[]): string {
  const summaries = items.filter((item: TimelineEntry) => item.type === 'reasoning').length
  const edits = items.filter((item: TimelineEntry) => item.type === 'file_change').length
  const browser = items.filter((item: TimelineEntry) => item.icon === 'browser' && item.type !== 'web_search').length
  const tools = items.length - summaries - edits - browser
  const commands = items.filter((item: TimelineEntry) => item.type === 'command_execution').length
  const failures = items.filter((item: TimelineEntry) => item.state === 'failed' ||
    (typeof item.exitCode === 'number' && item.exitCode !== 0)).length
  const running = items.some((item: TimelineEntry) => ['running','pending','in_progress','waiting'].includes(item.state))
  const label = items.length === 1 ? items[0].toolLabel || items[0].heading :
    [summaries ? '思考摘要' : '', browser ? browser + ' 次浏览器操作' : '', commands ? commands + ' 条命令' : '', edits ? edits + ' 次文件变更' : '',
      tools > commands ? (tools - commands) + ' 次工具调用' : ''].filter(Boolean).join(' · ')
  const state = items.length === 1 ? itemState(items[0].state) : running ? '进行中' : ''
  const failed = failures ? failures + ' 项失败' : ''
  if (items.length === 1 && failures) {
    const exit = items[0].exitCode
    return label + ' · 失败' + (typeof exit === 'number' ? ' · 退出码 ' + exit : '')
  }
  return [label, state, failed].filter(Boolean).join(' · ')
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
function foldSearch(value: string): string {
  return value.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g,'')
}
export function visible(shell: Shell, project: string, search: string, matches: MessageMatch[] = []): Thread[] {
  const names = new Map<string,string>()
  shell.projects.forEach((p: Project) => { if (!p.archivedAt) names.set(p.id,p.title) })
  const word = foldSearch(search.trim())
  const hits = new Set<string>(matches.map((item: MessageMatch) => item.threadId))
  return shell.threads.filter((t: Thread) => !t.deletedAt && !t.archivedAt && names.has(t.projectId) &&
    !t.lineage?.sideChat && t.lineage?.relationshipToParent !== 'subagent' && !t.lineage?.workflowStep &&
    (!project || project === t.projectId) &&
    (hits.has(t.id) || foldSearch([t.title, t.id, t.branch || '', t.group?.name || '', names.get(t.projectId) || '', t.latestVisibleMessage?.text || ''].join(' ')).includes(word))
  ).sort((a: Thread,b: Thread) => rank(a)-rank(b) || Number(!!b.pinnedAt) - Number(!!a.pinnedAt) ||
    ((a.pinnedAt && b.pinnedAt) ? (a.pinOrderKey || '').localeCompare(b.pinOrderKey || '') : 0) ||
    b.updatedAt.localeCompare(a.updatedAt))
}
// T3 Code 18152825, client-runtime/state/{threadList,threadGroups,threadSort,threadSettled}.
export function nextGroupToggles(keys: string[], key: string): string[] {
  return keys.includes(key) ? keys.filter((id: string) => id !== key) : keys.concat([key]).slice(-200)
}

export interface SidebarBlock {
  key: string
  name: string
  section: string
  items: Thread[]
  collapsed: boolean
  partial: boolean
  first: boolean
}

function threadTime(iso?: string): number {
  return iso ? Date.parse(iso) || 0 : 0
}

export function activeOrderKeyAt(timestamp: number): string {
  const limit = Math.pow(26,10) - 1
  let rest = limit - Math.max(0,Math.min(timestamp,limit))
  let digits = ''
  for (let i = 0; i < 10; i++) {
    digits = String.fromCharCode(97 + rest % 26) + digits
    rest = Math.floor(rest / 26)
  }
  return '0' + digits + 'n'
}

function sleeping(t: Thread, now: number): boolean {
  if (threadTime(t.snoozedUntil) <= now) return false
  const request = t.pendingRuntimeRequest
  if (t.hasPendingApprovals || (request && request.kind !== 'user_input') ||
    t.pendingSubagentRequest || (t.pendingGuestMessageCount || 0) > 0) return false
  if (t.hasPendingUserInput || request?.kind === 'user_input') {
    const question = threadTime(t.pendingUserInputAt || request?.createdAt)
    if (!question || !t.snoozedAt || question > threadTime(t.snoozedAt)) return false
  }
  if (t.status === 'failed' || t.status === 'error') {
    const failed = threadTime(t.latestRunCompletedAt || t.updatedAt)
    if (!failed || failed > threadTime(t.snoozedAt)) return false
  }
  return true
}

function threadCreated(t: Thread): number {
  return threadTime(t.createdAt)
}

function activeKey(t: Thread): string {
  return t.activeOrderKey || activeOrderKeyAt(Math.max(threadCreated(t),threadTime(t.unsettledAt)))
}

function orderMembers(members: Thread[], pinned: boolean): Map<string,string> {
  const keys = new Map<string,string>()
  const sorted = members.slice().sort((a: Thread,b: Thread) => threadCreated(a)-threadCreated(b) || a.id.localeCompare(b.id))
  const first = sorted[0]
  const positions = sorted.filter((t: Thread) => !!(pinned ? t.pinOrderKey : t.activeOrderKey))
  const firstKey = pinned ? first.pinOrderKey || '' : activeKey(first)
  let floor = firstKey
  if (floor) {
    for (const placed of positions) {
      const value = (pinned ? placed.pinOrderKey : placed.activeOrderKey) || ''
      if (value < floor) floor = value
    }
  }
  for (const t of sorted) {
    let key = t === first ? firstKey : (pinned ? t.pinOrderKey : t.activeOrderKey)
    if (!key) {
      let base = floor
      for (const placed of positions) {
        const value = (pinned ? placed.pinOrderKey : placed.activeOrderKey) || ''
        if ((pinned || threadTime(placed.activeOrderAt) < threadCreated(t)) && value > base) base = value
      }
      floor = base ? base + 'n' : ''
      key = floor
    }
    keys.set(t.id,key)
  }
  return keys
}

function compareKeys(left: string, right: string): number {
  return left === right ? 0 : left < right ? -1 : 1
}

export function threadShelves(rows: Thread[], toggled: string[], now: number): SidebarBlock[] {
  const pinned = new Set<string>()
  const groups = new Map<string,Thread[]>()
  const sections = new Map<string,Thread[]>()
  for (const t of rows) {
    if (t.group?.id) {
      const members = groups.get(t.group.id) || []
      members.push(t)
      groups.set(t.group.id,members)
    }
    const section = sleeping(t,now) ? 'snoozed' : t.settledOverride === 'settled' ? 'settled' :
      t.pinnedAt ? 'pinned' : 'active'
    if (section === 'pinned' && t.group) pinned.add(t.group.id)
    const shelf = sections.get(section) || []
    shelf.push(t)
    sections.set(section,shelf)
  }
  const result: SidebarBlock[] = []
  for (const section of ['pinned','active','snoozed','settled']) {
    const rowsInShelf = sections.get(section) || []
    const ungrouped: Thread[] = []
    const blocks = new Map<string,SidebarBlock>()
    const parked = section === 'settled' || section === 'snoozed'
    for (const t of rowsInShelf) {
      if (!t.group?.id) { ungrouped.push(t); continue }
      const id = t.group.id
      if (section === 'active' && pinned.has(id)) continue
      const key = parked ? section + ':' + id : id
      let block = blocks.get(id)
      if (!block) {
        block = {key:key,name:(t.group.icon?.emoji || t.group.icon?.text || '') + (t.group.icon ? ' ' : '') + t.group.name,section:section,items:[],first:false,partial:false,
          collapsed:toggled.includes(key) !== parked}
        blocks.set(id,block)
      }
      block.items.push(t)
    }
    if (section === 'pinned') {
      for (const t of sections.get('active') || []) {
        if (t.group) blocks.get(t.group.id)?.items.push(t)
      }
    }
    const ordered: SidebarBlock[] = []
    const keys = new Map<string,string>()
    const oldest = new Map<string,number>()
    blocks.forEach((block: SidebarBlock,id: string) => {
      const context = groups.get(id) || block.items
      block.partial = context.length > block.items.length
      const members = section === 'pinned' ? block.items : context
      const positions = orderMembers(members,section === 'pinned')
      let start = Infinity
      for (const t of members) start = Math.min(start,threadCreated(t))
      oldest.set(id,start)
      for (const t of block.items) keys.set(t.id,positions.get(t.id) || '')
      ordered.push(block)
    })
    for (const t of ungrouped) {
      keys.set(t.id,section === 'pinned' ? t.pinOrderKey || '' : activeKey(t))
      ordered.push({key:'thread:' + t.id,name:'',section:section,items:[t],collapsed:false,partial:false,first:false})
    }
    const compare = (a: Thread,b: Thread): number => {
      if (section === 'snoozed') return threadTime(a.snoozedUntil)-threadTime(b.snoozedUntil) || a.id.localeCompare(b.id)
      if (section === 'settled') return threadTime(b.settledAt || b.updatedAt)-threadTime(a.settledAt || a.updatedAt) ||
        compareKeys(a.id,b.id)
      const left = keys.get(a.id) || ''
      const right = keys.get(b.id) || ''
      if (section === 'pinned' && (!left || !right)) {
        if (left || right) return left ? -1 : 1
        const ta = a.group ? oldest.get(a.group.id) || 0 : threadCreated(a)
        const tb = b.group ? oldest.get(b.group.id) || 0 : threadCreated(b)
        return tb-ta || (a.group?.id || '').localeCompare(b.group?.id || '') ||
          threadCreated(a)-threadCreated(b) || a.id.localeCompare(b.id)
      }
      return compareKeys(left,right) || a.id.localeCompare(b.id)
    }
    for (const block of ordered) block.items.sort(compare)
    // Preserve the user's running-first override on the final active blocks.
    // Manual order, pinned/parked shelves and group membership remain meaningful.
    const working = new Set<string>()
    if (section === 'active') {
      for (const block of ordered) {
        if (block.items.some((item: Thread) => rank(item) === 1)) working.add(block.key)
      }
    }
    ordered.sort((a: SidebarBlock,b: SidebarBlock) => {
      if (section === 'active') {
        const running = Number(working.has(b.key))-Number(working.has(a.key))
        if (running) return running
      }
      if (section === 'active' || section === 'snoozed') {
        const grouped = Number(!!b.name)-Number(!!a.name)
        if (grouped) return grouped
      }
      return compare(a.items[0],b.items[0])
    })
    if (ordered.length) ordered[0].first = true
    for (const block of ordered) result.push(block)
  }
  return result
}

export interface ThreadFork {
  type: string; commandId: string; sourceThreadId: string; targetThreadId: string
  createdBy: string; creationSource: string; sideChat?: boolean; title: string; sourcePoint: Mode
}

export function forkAtRun(sourceThreadId: string, targetThreadId: string, commandId: string, runId: string, title: string): ThreadFork {
  return { type:'thread.fork', commandId, sourceThreadId, targetThreadId, createdBy:'user',
    creationSource:'mobile', title, sourcePoint:{type:'run',runId} }
}

export function sideChatFork(sourceThreadId: string, targetThreadId: string, commandId: string): ThreadFork {
  return { type:'thread.fork', commandId, sourceThreadId, targetThreadId, createdBy:'user',
    creationSource:'mobile', sideChat:true, title:'Side Chat', sourcePoint:{type:'latest_stable'} }
}

export function previewMessages(lines: TimelineEntry[]): TimelineEntry[] {
  return lines.filter(row => row.type === 'assistant_message' || row.type === 'user_message')
}

export function sideChats(threads: Thread[], parent: string): Thread[] {
  return threads.filter(t => !t.archivedAt && !t.deletedAt && t.lineage?.sideChat &&
    t.lineage.parentThreadId === parent).sort((a,b) => b.updatedAt.localeCompare(a.updatedAt))
}

export function canStartSideChat(thread?: Thread): boolean {
  return !!thread && !thread.archivedAt && !thread.deletedAt && !!thread.latestRunId &&
    !thread.lineage?.sideChat && thread.lineage?.relationshipToParent !== 'subagent'
}

// Available window width in vp, including the navigation rail.
// apps/mobile/src/lib/layout.ts: Android without native safe-area or hinge overrides.
export function workspaceLayout(width: number, height: number): string {
  if (height < 600 || width < 600) return 'phone'
  return width < 720 ? 'drawer' : 'split'
}

export function workspaceWidth(width: number, rail: boolean): number {
  return Math.max(0,width - (rail ? 72 : 0))
}

export function androidSidebarWidth(width: number): number {
  return Math.min(380,Math.max(280,Math.round(width * 0.32)))
}

export function androidInspectorWidth(viewport: number, split: boolean): number {
  if (!split || viewport < 820) return 0
  return Math.max(260,Math.min(Math.round(viewport * 0.4),viewport * 0.6,viewport - 320))
}

export function sidebarBesideInspector(viewport: number, sidebar: number, inspector: number): boolean {
  return !inspector || viewport-sidebar-inspector >= 320
}

export function paneWidths(width: number, desired: number, sidebar: boolean, companion: boolean): number[] {
  const left = sidebar ? Math.min(desired,Math.floor(width * 0.46),companion ? width - 700 : width) : 0
  const right = companion ? Math.min(410,Math.floor((width - left) * 0.44),width - left - 390) : 0
  return [left,right]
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
export function frame(c: Command | ThreadFork): string {
  const f: Frame = {_tag:'Request',id:'1',tag:'orchestration.dispatchCommand',headers:[],payload:c}
  return JSON.stringify(f)
}
export function receipt(data: string): string {
  const r: Envelope = JSON.parse(data) as Envelope
  if (r._tag !== 'Exit' || r.requestId !== '1') return ''
  return r.exit?._tag === 'Success' && Number.isSafeInteger(r.exit.value?.sequence) &&
    (r.exit.value?.sequence ?? -1) >= 0 ? 'ok' : 'failed'
}

// Mobile navigation-tab-order.ts shares one position between PRs and issues.
export function projectSlot(last: string, pullRequests: boolean, issues: boolean): string {
  return issues && (last === 'issues' || !pullRequests) ? 'issues' : 'pr'
}

export interface QuoteSelection {
  id: string; messageId: string; origin: string; text: string; start: number; end: number
}
function pathSegment(text: string): string {
  return encodeURIComponent(text).replace(/[!'()*]/g,(c: string) => '%' + c.charCodeAt(0).toString(16).toUpperCase())
}
function quoteField(text: string): string {
  return encodeURIComponent(text).replace(/[!'()~]/g,(c: string) => '%' +
    c.charCodeAt(0).toString(16).toUpperCase()).replace(/%20/g,'+')
}
function splitsPair(text: string,n: number): boolean {
  return text.charCodeAt(n-1) >= 0xd800 && text.charCodeAt(n-1) <= 0xdbff &&
    text.charCodeAt(n) >= 0xdc00 && text.charCodeAt(n) <= 0xdfff
}
export function assistantQuote(env: string,id: string,message: string,body: string,from: number,to: number): string {
  if (!env || !id || !message || from < 0 || to <= from || to > body.length || to-from > 8000 ||
    splitsPair(body,from) || splitsPair(body,to)) return ''
  const quote = body.slice(from,to)
  if (!quote.trim()) return ''
  const normalized = body.replace(/\s+/g,' ')
  let start = body.slice(0,from).replace(/\s+/g,' ').length
  if (from > 0 && /\s/.test(body[from-1]) && /\s/.test(body[from])) start--
  const end = body.slice(0,to).replace(/\s+/g,' ').length
  let left = Math.max(0,start-32)
  let right = Math.min(normalized.length,end+32)
  if (splitsPair(normalized,left)) left++
  if (splitsPair(normalized,right)) right--
  try {
    const path = pathSegment(env)+'/'+pathSegment(id)+'/'+pathSegment(message)
    return '[Assistant quote](t3-citation://v1/' + path + '?text=' + quoteField(quote) +
      '&start=' + start + '&end=' + end + '&prefix=' + quoteField(normalized.slice(left,start)) +
      '&suffix=' + quoteField(normalized.slice(end,right)) + ')'
  } catch (_) { return '' }
}

export function threadReference(env: string,id: string): string {
  if (!env || !id) return ''
  const strict = (value: string): string => pathSegment(value).replace(/\./g,'%2E').replace(/~/g,'%7E')
  return 'https://app.t3.codes/threads/' + strict(env) + '/' + strict(id)
}
export function toggleThreadSelection(ids: string[],id: string): string[] {
  return ids.includes(id) ? ids.filter((key: string) => key !== id) : ids.concat([id])
}

export interface StepCluster {
  kind:string; names:string[]; start:number; end:number; complete:boolean
}

export function workflowClusters(detail:WorkflowDetail):StepCluster[] {
  const rows:StepCluster[]=[]
  const linked = new Set<string>()
  for (const child of detail.children || []) {
    if (child.parentRunId === detail.run.runId && child.parentStep) linked.add(child.parentStep)
  }
  for (const step of detail.steps) {
    if (step.kind==='step' && step.name.endsWith('/start') && linked.has(step.name.slice(0,-6))) continue
    const start = Date.parse(step.startedAt || '')
    const end = step.status==='running' ? Number.POSITIVE_INFINITY : Date.parse(step.endedAt || '')
    const fast = (step.kind==='step' || step.kind==='queue') && step.status==='completed' &&
      step.attempts===1 && end>=start && end-start < 1000
    const prev=rows[rows.length-1]
    if (prev && ((fast && prev.kind==='quick') || (!fast && prev.kind!=='quick' &&
        start < prev.end && prev.start<end))) {
      prev.end=Math.max(prev.end,end)
      prev.names.push(step.name)
      prev.complete=prev.complete && step.status==='completed'
      if (!fast) prev.kind='together'
    } else {
      rows.push({kind:fast?'quick':'step',names:[step.name],start:start,end:end,complete:step.status==='completed'})
    }
  }
  return rows
}
