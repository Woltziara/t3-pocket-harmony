import { scanBarcode } from '@kit.ScanKit'
import { util } from '@kit.ArkTS'
import { common, ConfigurationConstant } from '@kit.AbilityKit'
import { KeyboardAvoidMode } from '@kit.ArkUI'
import { preferences } from '@kit.ArkData'
import { pasteboard } from '@kit.BasicServicesKit'
import { ApprovalOption, busy, CatalogCommand, Command, createThread, Environment, InputOption, InputQuestion, isApproval, itemState, label, Folder, McpGateway, McpServer, PhotoInfo, ProviderCatalog, StudioCatalog, QueuedRun, RuntimeRequest, SecretField, SecretAnswer, SecretResponse, secretReference, TimelineEntry, Model, pairing, Project, projectCreate, queueText, rank, sendText, Session, Thread, updateTimelineText, visible, WorkflowAction, WorkflowChoice, WorkflowDetail, WorkflowQuestion, WorkflowRun, WorkflowSnapshot, WorkflowStep, WorkflowSummary, workflowChoices, workflowLabel } from '../Wire'
import { WorkSummary, updateWorkSummary } from '../form/WorkSummary'
import { Workspace } from './Workspace'
import { choose, chooseDocument, Photo, saveDocument } from '../Photo'
import { askNotifications, cancelReminder, notifyLocally, reminderKey } from '../Reminder'
import { MarkdownBlock, MarkdownSpan, markdownBlocks, markdownInline, markdownLink } from '../Markdown'
import { SnapshotVersion, PendingSend, TextDelta, appendTextDelta, matchesSend, acceptSnapshot, threadStreamChanged } from '../Recovery'
import { answerSecret, storePastedSecret, CommandRejected, uploadPhoto, addProject, describe, dispatch, downloadAttachment, fetchFeed, fetchFolders, fetchMcp, fetchShell, forget, login, remember, restore, studioRead, subscribe, workflowDetail, workflowOperation } from '../Studio'

interface OrchestrationStreamItem extends TextDelta { kind: string; eventLogId?: string; sequence?: number; event?: StreamEvent }
interface StreamEvent { threadId: string }
interface WorkflowSubscription { changes: boolean }
interface ShellCursor { eventLogId: string; afterSequence: number; requestCompletionMarker: boolean }
interface ThreadCursor extends ShellCursor { threadId: string; acceptTextDeltas: boolean }
interface ReminderRoute { environmentId: string; workspaceKey: string; threadId: string; expiresAt: number }
interface AnswerDraft { id: string; values: string[] }
interface CatalogQuery {}
interface RequestReply { threadId: string; turnItemId: string; answer?: string | DeclineReply; includeConversation?: boolean }
interface DeclineReply { type: string }
interface ArchiveOptions { compactShell: boolean }
interface ArchiveSnapshot { threads: Thread[] }
interface SavedStudio { key: string; origin: string }

const ink = $r('app.color.ui_text')
const accent = $r('app.color.ui_accent')
const onAccent = $r('app.color.ui_on_accent')
const grey = $r('app.color.ui_muted')
const paper = $r('app.color.ui_canvas')
const fill = $r('app.color.ui_fill')
const selected = $r('app.color.ui_selected')
const line = $r('app.color.ui_line')
const amber = $r('app.color.ui_attention')
const green = $r('app.color.ui_online')

function timeLabel(date: string): string {
  const d = new Date(date)
  return d.toDateString() === new Date().toDateString() ?
    ('0'+d.getHours()).slice(-2)+':'+('0'+d.getMinutes()).slice(-2) : (d.getMonth()+1)+'/'+d.getDate()
}

@Entry
@Component
struct Index {
  @StorageLink('pocketForeground') @Watch('onForegroundChanged') foreground: boolean = true
  @State screen: string = 'loading'
  @State link: string = ''
  @State origin: string = ''
  @State environment?: Environment = undefined
  @State savedStudios: SavedStudio[] = []
  @State authError: string = ''
  @State busyAuth: boolean = false
  @State wide: boolean = false
  @State projects: Project[] = []
  @State threads: Thread[] = []
  @State search: string = ''
  @State filterId: string = ''
  @State current: string = ''
  @State lines: TimelineEntry[] = []
  private timelineKeys: WeakMap<TimelineEntry,string> = new WeakMap<TimelineEntry,string>()
  @State heldSend: boolean = false
  private shellVersion?: SnapshotVersion = undefined
  private feedVersion?: SnapshotVersion = undefined
  @State draft: string = ''
  @State offline: string = ''
  @State feedback: string = ''
  @State pending: boolean = false
  @State loaded: boolean = false
  @State runtimeRequests: RuntimeRequest[] = []
  @State answerDrafts: AnswerDraft[] = []
  @State actionRequest: string = ''
  @State actionUnconfirmed: string = ''
  @State expandedDiff: string = ''
  @State queued: QueuedRun[] = []
  @State queueExpanded: boolean = false
  @State editQueuedId: string = ''
  @State editQueuedText: string = ''
  private editQueuedOriginal: string = ''
  @State limited: boolean = false
  @State creating: boolean = false
  @State sidebarOpen: boolean = true
  @State wideSidebarOpen: boolean = true
  @State sidebarWidth: number = 324
  @State viewportWidth: number = 0
  @State appearance: number = 0
  @State defaultInstance: string = ''
  @State defaultModel: string = ''
  @State addMode: string = 'thread'
  @State folderPath: string = ''
  @State folderEntries: Folder[] = []
  @State folderLoading: boolean = false
  @State folderError: string = ''
  @State folderName: string = ''
  @State makeFolder: boolean = false
  @State updatingPair: boolean = false
  private folderRequest: number = 0
  @State mcp: McpGateway | undefined = undefined
  @State mcpLoading: boolean = false
  @State studioProviders: ProviderCatalog[] = []
  @State pastedFiles: boolean = false
  @State catalogError: string = ''
  private catalogSession: Session | undefined = undefined
  @State mcpError: string = ''
  private prefs: preferences.Preferences | undefined = undefined
  private startWidth: number = 324
  @State listScope: number = 0
  @State newProjectId: string = ''
  @State settledExpanded: boolean = true
  @State title: string = ''
  @State selectedModel: number = 0
  @State reminders: boolean = false
  @State alertId: string = ''
  @State alertText: string = ''
  @State newest: boolean = true
  @State refreshing: boolean = false
  @State connecting: boolean = true
  @State photoUri: string = ''
  @State attachmentName: string = ''
  @State attachmentImage: boolean = false
  @State savingAttachment: boolean = false
  private photos: Map<string,Photo> = new Map()
  private session: Session = {origin:'',token:''}
  private active: boolean = true
  private epoch: number = 0
  private timer: number = -1
  private refreshFromStream: number = -1
  private streamDirty: boolean = false
  private stopShell: (() => void) | undefined = undefined
  private stopThread: (() => void) | undefined = undefined
  private shellLog: string = ''
  private streamThread: string = ''
  private overlaySequence: number = -1
  private shellStreamRetryAt: number = 0
  private threadStreamRetryAt: number = 0
  @State secretItem?: TimelineEntry = undefined
  @State secretName: string = ''
  @State secretFields: SecretField[] = []
  @State secretValues: AnswerDraft[] = []
  @State secretError: string = ''
  @State archived: Thread[] = []
  @State archiveId: string = ''
  @State archiveLines: TimelineEntry[] = []
  @State archiveError: string = ''
  @State archiveBusy: boolean = false
  private archiveRevision: number = 0
  private visitThread: string = ''
  @State workspaceProject?: Project = undefined
  @State workflowList?: WorkflowSnapshot = undefined
  @State workflowRun?: WorkflowDetail = undefined
  @State workflowId: string = ''
  @State workflowError: string = ''
  @State workflowReason: string = ''
  @State workflowSearch: string = ''
  @State workflowSaving: boolean = false
  @State workflowUnconfirmed: string = ''
  private workflowGeneration: number = 0
  private stopWorkflow: (() => void) | undefined = undefined
  private drafts: Map<string,string> = new Map()
  private positions: Map<string,number> = new Map()
  private scroll: Scroller = new Scroller()
  private version: string = ''
  private allHistory: boolean = false
  private retries: number = 0

  aboutToAppear(): void {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE_WITH_CARET)
    this.loadSettings()
    this.start()
  }
  loadSettings(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      this.prefs = preferences.getPreferencesSync(context, { name: 'pocket-ui' })
      this.sidebarWidth = Number(this.prefs.getSync('sidebarWidth', 324))
      this.appearance = Number(this.prefs.getSync('appearance', 0))
      this.defaultInstance = String(this.prefs.getSync('defaultInstance', ''))
      this.defaultModel = String(this.prefs.getSync('defaultModel', ''))
      this.reminders = Boolean(this.prefs.getSync('localReminders',false))
      this.applyAppearance()
    } catch (e) {}
  }
  async saveSettings(): Promise<void> {
    const prefs = this.prefs
    if (!prefs) { this.feedback = '手机暂时无法保存设置'; return }
    try {
      prefs.putSync('sidebarWidth', this.sidebarWidth)
      prefs.putSync('appearance', this.appearance)
      prefs.putSync('defaultInstance', this.defaultInstance)
      prefs.putSync('defaultModel', this.defaultModel)
      prefs.putSync('localReminders',this.reminders)
      await prefs.flush()
    } catch (e) { this.feedback = '手机暂时无法保存设置' }
  }
  applyAppearance(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET
      if (this.appearance === 1) mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
      if (this.appearance === 2) mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK
      context.getApplicationContext().setColorMode(mode)
    } catch (e) { this.feedback = '无法切换外观' }
  }
  paneWidth(): number {
    return Math.min(this.sidebarWidth, Math.floor(this.viewportWidth * 0.46))
  }
  sidebarVisible(): boolean {
    return !this.current || (this.wide ? this.wideSidebarOpen : this.sidebarOpen)
  }
  toggleSidebar(): void {
    this.getUIContext().getFocusController().clearFocus()
    if (this.wide) this.wideSidebarOpen = !this.wideSidebarOpen
    else this.sidebarOpen = !this.sidebarOpen
  }
  onPageHide(): void {
    if (!this.active) return
    this.active = false
    if (this.screen === 'secret') this.closeSecret()
    this.epoch++
    this.refreshing = false
    this.connecting = true
    clearTimeout(this.timer)
    this.closeStreams()
    this.stopWorkflow?.()
    this.stopWorkflow = undefined
    this.workflowGeneration++
  }
  onPageShow(): void {
    this.active = true
    this.environment = undefined
    if (this.screen === 'desk' && !this.refreshing) this.sync()
    if (this.screen === 'workflows') this.watchWorkflows()
  }
  onForegroundChanged(): void {
    if (!this.foreground) this.onPageHide()
    else if (!this.active) this.onPageShow()
  }
  aboutToDisappear(): void { this.onPageHide(); this.epoch++ }
  onBackPress(): boolean {
    if (this.pending || this.busyAuth) return true
    if (this.screen === 'secret') { this.closeSecret(); return true }
    if (this.screen === 'workspace') { this.closeWorkspace(); return true }
    if (this.screen === 'archive') { this.backArchive(); return true }
    if (this.screen === 'pair' && this.updatingPair) { this.cancelPairUpdate(); return true }
    if (this.creating) { this.closeNew(); return true }
    if (this.screen === 'workflows') {
      if (!this.workflowSaving) {
        if (this.workflowId) this.selectWorkflow('')
        else this.leaveWorkflows()
      }
      return true
    }
    if (this.screen === 'settings') { this.screen = 'desk'; this.sync(); return true }
    if (this.current && !this.wide && !this.sidebarOpen) { this.sidebarOpen = true; return true }
    return false
  }
  async start(): Promise<void> {
    try {
      const s = await restore()
      await this.listStudios()
      if (s) {
        if (!s.workspaceKey) {
          s.workspaceKey = util.generateRandomUUID()
          await remember(s)
        }
        this.enter(s)
        return
      }
    } catch (e) { this.authError = (e as Error).message }
    this.screen = 'pair'
  }
  savedKeys(): string[] {
    try {
      const keys = JSON.parse(String(this.prefs?.getSync('studioKeys','[]') ?? '[]')) as string[]
      return Array.isArray(keys) ? keys.filter((key: string) => typeof key === 'string' && /^[0-9a-f-]{36}$/.test(key)) : []
    } catch (e) { return [] }
  }
  async listStudios(): Promise<void> {
    const studios: SavedStudio[] = []
    for (const key of this.savedKeys()) {
      try {
        const session = await restore(key)
        if (session?.workspaceKey === key) studios.push({key:key,origin:session.origin})
      } catch (e) {}
    }
    this.savedStudios = studios
  }
  async rememberStudio(s: Session): Promise<void> {
    await remember(s)
    if (s.workspaceKey && this.prefs) {
      const keys = new Set(this.savedKeys())
      keys.add(s.workspaceKey)
      this.prefs.putSync('studioKeys',JSON.stringify(Array.from(keys)))
      await this.prefs.flush()
      await this.listStudios()
    }
  }
  async switchStudio(key: string): Promise<void> {
    if (this.busyAuth || this.pending || key === this.session.workspaceKey || !this.savedKeys().includes(key)) return
    this.busyAuth = true
    try {
      const s = await restore(key)
      if (!s || s.workspaceKey !== key) throw new Error('该 Studio 连接已不存在')
      await describe(s)
      await fetchShell(s)
      await remember(s)
      this.updatingPair = false
      this.enter(s)
    } catch (e) { this.authError = (e as Error).message }
    finally { this.busyAuth = false }
  }
  enter(s: Session): void {
    this.epoch++
    this.closeStreams()
    this.connecting = true
    this.drafts.clear(); this.photos.clear(); this.positions.clear()
    this.current = ''; this.draft = ''; this.showAttachment(undefined); this.lines = []
    this.visitThread = ''
    this.projects = []; this.threads = []; this.filterId = ''; this.search = ''; this.newProjectId = ''
    this.mcp = undefined; this.mcpError = ''
    this.studioProviders = []; this.pastedFiles = false; this.catalogSession = undefined; this.catalogError = ''
    this.alertId = ''; this.alertText = ''
    this.offline = ''; this.actionUnconfirmed = ''; this.retries = 0
    this.sidebarOpen = true; this.loaded = false; this.limited = false; this.allHistory = false
    this.folderRequest++; this.folderPath = ''; this.folderEntries = []; this.folderLoading = false
    this.shellVersion = undefined
    this.feedVersion = undefined
    this.session = s
    this.clearWorkSummary()
    cancelReminder()
    this.environment = undefined
    this.workflowUnconfirmed = ''
    this.resetRuntime()
    try { this.current = String(this.prefs?.getSync('selection:' + s.workspaceKey,'' ) || '') } catch (e) {}
    this.sidebarOpen = !this.current
    this.draft = this.readDraft(this.current)
    this.heldSend = !!this.pendingSend(this.current)
    this.origin = s.origin
    this.screen = 'desk'
    this.link = ''
    this.authError = ''
    this.sync()
  }
  async scan(): Promise<void> {
    if (this.busyAuth) return
    this.authError = ''
    try {
      const result = await scanBarcode.startScanForResult(this.getUIContext().getHostContext()!,{enableMultiMode:false})
      this.link = result.originalValue
      this.authError = '请核对上方的 Studio 地址'
      pairing(this.link)
    } catch (e) { this.link = ''; this.authError = '未识别配对链接，可以重新扫码或粘贴链接' }
  }
  host(): string {
    try { return pairing(this.link).origin } catch (e) { return '' }
  }
  async pair(): Promise<void> {
    if (this.busyAuth) return
    this.busyAuth = true
    this.authError = ''
    try {
      const wasUpdating = this.updatingPair
      const s = await login(pairing(this.link))
      const sameStudio = this.session.environmentId === s.environmentId && this.session.token === s.token
      if (sameStudio) s.workspaceKey = this.session.workspaceKey
      try { await this.rememberStudio(s) } catch (e) { this.feedback = '设备无法完整保存配对' }
      this.updatingPair = false
      this.enter(s)
      if (wasUpdating && this.creating && this.addMode === 'project') this.browse('~/')
    } catch (e) { this.authError = (e as Error).message }
    finally { this.busyAuth = false }
  }
  async disconnect(): Promise<void> {
    if (this.pending) return
    this.epoch++
    clearTimeout(this.timer)
    this.closeStreams()
    const key = this.session.workspaceKey
    try { await forget(key) } catch(e) { this.authError = (e as Error).message; return }
    if (key && this.prefs) {
      try {
        const drafts = 'draft:' + encodeURIComponent(key) + ':'
        const sends = 'send:' + encodeURIComponent(key) + ':'
        Object.keys(this.prefs.getAllSync()).forEach((entry: string) => {
          if (entry.startsWith(drafts) || entry.startsWith(sends) || entry === 'selection:' + key) this.prefs?.deleteSync(entry)
        })
        this.prefs.putSync('studioKeys',JSON.stringify(this.savedKeys().filter((entry: string) => entry !== key)))
        await this.prefs.flush()
      } catch (e) { this.authError = '连接已解除，无法清理全部设备草稿' }
    }
    await this.listStudios()
    cancelReminder()
    this.clearWorkSummary()
    this.alertId = this.alertText = ''
    this.drafts.clear()
    this.photos.clear()
    this.showAttachment(undefined)
    this.positions.clear()
    this.session = {origin:'',token:''}
    this.environment = undefined
    this.studioProviders = []; this.pastedFiles = false; this.catalogSession = undefined
    this.resetRuntime()
    this.heldSend = false
    this.origin = this.draft = this.current = this.filterId = this.search = this.title = ''
    this.feedback = this.offline = ''
    this.projects = []; this.threads = []; this.lines = []
    this.loaded = false; this.refreshing = false; this.creating = false; this.retries = 0
    this.sidebarOpen = true; this.newProjectId = ''; this.listScope = 0; this.mcp = undefined; this.mcpError = ''
    this.folderRequest++; this.folderPath = ''; this.folderEntries = []; this.folderLoading = false
    this.folderError = ''; this.folderName = ''; this.makeFolder = false
    this.screen = 'pair'
  }
  rows(): Thread[] {
    const rows = visible({ projects: this.projects, threads: this.threads }, this.filterId, this.search)
    return this.listScope === 0 ? rows : rows.filter((t: Thread) => rank(t) === this.listScope - 1)
  }
  thread(): Thread | undefined { return this.threads.find((t: Thread) => t.id === this.current) }
  projectName(id: string): string { return this.projects.find((p: Project) => p.id === id)?.title || '项目' }
  knownModels(): Model[] {
    const found: Model[] = []
    const add = (model: Model | undefined): void => {
      if (model && !found.some((m: Model) => m.instanceId === model.instanceId && m.model === model.model)) {
        found.push(model)
      }
    }
    for (const provider of this.studioProviders) {
      if (provider.enabled !== true || provider.installed === false) continue
      for (const model of provider.models ?? []) {
        if (model.slug && !model.isLegacy) add({instanceId:provider.instanceId,model:model.slug})
      }
    }
    this.projects.forEach((p: Project) => add(p.defaultModelSelection))
    this.threads.forEach((t: Thread) => { if (!t.deletedAt) add(t.modelSelection) })
    return found
  }
  models(): Model[] {
    const known = this.knownModels()
    const userDefault = known.find((m: Model) => m.instanceId === this.defaultInstance && m.model === this.defaultModel)
    const projectDefault = this.projects.find((p: Project) => p.id === this.newProjectId)?.defaultModelSelection
    const first = userDefault || projectDefault
    if (first) return [first, ...known.filter((m: Model) => m.instanceId !== first.instanceId || m.model !== first.model)]
    return known
  }
  setDefault(instance: string, model: string): void {
    this.defaultInstance = instance
    this.defaultModel = model
    this.saveSettings()
  }
  open(id: string): void {
    if (this.pending) return
    this.sidebarOpen = !id
    if (this.alertId === id) this.alertId = this.alertText = ''
    if (this.current === id) { this.sync(); return }
    this.stopThread?.()
    this.stopThread = undefined
    this.streamThread = ''
    this.overlaySequence = -1
    this.threadStreamRetryAt = 0
    if (this.current) this.drafts.set(this.current,this.draft)
    this.current = id
    this.visitThread = id
    this.resetRuntime()
    try {
      this.prefs?.putSync('selection:' + this.session.workspaceKey,id)
      this.prefs?.flush().catch(() => {})
    } catch (e) {}
    this.feedVersion = undefined
    this.heldSend = !!this.pendingSend(id)
    this.showAttachment(this.photos.get(id))
    this.draft = this.readDraft(id)
    this.feedback = ''
    this.lines = []
    this.loaded = false
    this.limited = false
    this.allHistory = false
    this.version = ''
    this.newest = true
    this.sync()
  }
  closeStreams(): void {
    this.stopShell?.()
    this.stopThread?.()
    this.stopShell = undefined
    this.stopThread = undefined
    this.shellLog = ''
    this.streamThread = ''
    this.overlaySequence = -1
    this.shellStreamRetryAt = 0
    this.threadStreamRetryAt = 0
    clearTimeout(this.refreshFromStream)
    this.streamDirty = false
  }
  invalidateSnapshot(): void {
    this.streamDirty = true
    clearTimeout(this.refreshFromStream)
    if (!this.refreshing) {
      this.refreshFromStream = setTimeout(() => {
        if (this.streamDirty && !this.refreshing) this.sync()
      },140)
    }
  }
  watchServer(shell: SnapshotVersion, id: string): void {
    const log = shell.eventLogId
    if (!log || shell.snapshotSequence === undefined) return
    if (this.shellLog && this.shellLog !== log) this.closeStreams()
    this.shellLog = log
    if (!this.stopShell && Date.now() >= this.shellStreamRetryAt) {
      const cursor: ShellCursor = { eventLogId:log, afterSequence:shell.snapshotSequence, requestCompletionMarker:true }
      this.stopShell = subscribe(this.session,'orchestration.subscribeShell',cursor,(value: Object) => {
        const item = value as OrchestrationStreamItem
        if (item.kind === 'snapshot' || item.kind === 'snapshot-required' ||
          (item.kind === 'synchronized' && item.eventLogId && item.eventLogId !== this.shellLog) ||
          (item.sequence !== undefined && item.kind !== 'cursor' &&
            item.sequence > (this.shellVersion?.snapshotSequence ?? -1))) this.invalidateSnapshot()
      },() => {
        this.stopShell = undefined
        this.shellStreamRetryAt = Date.now() + 10000
        this.invalidateSnapshot()
      })
    }
    const feed = this.feedVersion
    if (!id || feed?.eventLogId !== log || feed.snapshotSequence === undefined ||
        this.stopThread || Date.now() < this.threadStreamRetryAt) return
    this.streamThread = id
    const cursor: ThreadCursor = { threadId:id, eventLogId:log, afterSequence:feed.snapshotSequence,
      requestCompletionMarker:true, acceptTextDeltas:true }
    this.stopThread = subscribe(this.session,'orchestration.subscribeThread',cursor,(value: Object) => {
      if (id !== this.current || this.streamThread !== id) return
      const item = value as OrchestrationStreamItem
      if (item.kind === 'text-delta') this.applyLiveText(item)
      if (threadStreamChanged(item,id,this.feedVersion?.snapshotSequence ?? -1)) this.invalidateSnapshot()
    },() => {
      this.stopThread = undefined
      this.threadStreamRetryAt = Date.now() + 10000
      this.invalidateSnapshot()
    })
  }
  timelineKey(row: TimelineEntry): string {
    // 快照和流式更新都替换变化的消息对象，未变化的消息可复用内容键。
    const cached = this.timelineKeys.get(row)
    if (cached !== undefined) return cached
    const key = JSON.stringify(row)
    this.timelineKeys.set(row,key)
    return key
  }
  applyLiveText(delta: OrchestrationStreamItem): void {
    const sequence = delta.sequence
    if (sequence === undefined || sequence <= Math.max(this.feedVersion?.snapshotSequence ?? -1,this.overlaySequence)) return
    const target = this.lines.find((row: TimelineEntry) => row.ownMessage && row.originThread === this.current &&
      (delta.target === 'message' ? row.type === 'assistant_message' && row.messageId === delta.id &&
        (!delta.mirrorItemId || row.itemId === delta.mirrorItemId) :
        !!(delta.mirrorItemId || delta.id) && row.itemId === (delta.mirrorItemId || delta.id) &&
        (row.type === 'reasoning' || row.type === 'proposed_plan')))
    if (!target || !target.streaming) return
    const text = appendTextDelta(target.text,delta)
    if (text === undefined) return
    this.overlaySequence = sequence
    const updated = updateTimelineText(target,text,delta.done !== true)
    this.lines = this.lines.map((row: TimelineEntry) => row.key === target.key ? updated : row)
  }
  async sync(force: boolean = true): Promise<void> {
    if (!this.active || this.screen !== 'desk' || !this.session.token) return
    clearTimeout(this.timer)
    clearTimeout(this.refreshFromStream)
    this.streamDirty = false
    const run = ++this.epoch
    const id = this.current
    const session = this.session
    this.refreshing = true
    try {
      if (!this.environment || this.retries) {
        const descriptor = await describe(session)
        if (run !== this.epoch) return
        if (!session.environmentId) {
          session.environmentId = descriptor.environmentId
          try { await this.rememberStudio(session) }
          catch (e) { this.feedback = 'Studio 身份已确认，设备暂时无法保存更新' }
          if (run !== this.epoch) return
        }
        this.environment = descriptor
      }
      const shell = await fetchShell(session)
      if (run !== this.epoch) return
      if (!acceptSnapshot(this.shellVersion,shell)) throw new Error('Studio 返回了较早的列表，等待重新同步')
      if (this.shellVersion?.eventLogId && shell.eventLogId !== this.shellVersion.eventLogId) {
        this.overlaySequence = -1
        this.feedVersion = undefined
        this.lines = []
        this.loaded = false
      }
      this.shellVersion = shell
      this.projects = shell.projects.filter((p: Project) => !p.archivedAt)
      const previous = new Map<string,Thread>()
      this.threads.forEach((old: Thread) => previous.set(old.id,old))
      const changed = shell.threads.find((next: Thread) => {
        const old = previous.get(next.id)
        return !!old && next.id !== id && !next.archivedAt && !next.deletedAt &&
          ((busy(old) && !busy(next) && !next.latestRunQuiet) || (rank(old) !== 0 && rank(next) === 0))
      })
      if (changed) {
        this.alertId = changed.id
        this.alertText = label(changed)+' · '+changed.title
        this.publishReminder(changed,rank(changed) === 0)
      }
      this.threads = shell.threads
      this.publishWorkSummary()
      if (this.openReminder()) return
      const t = this.thread()
      if (id && (!t || t.deletedAt || t.archivedAt)) {
        if (this.pending) return
        this.open('')
        this.feedback = '会话已归档或移除，请选择其他会话'
        return
      }
      if (t && (force || !this.loaded || t.updatedAt !== this.version || busy(t) || this.heldSend)) {
        const data = await fetchFeed(this.session,id,this.allHistory)
        if (run !== this.epoch) return
        if (this.shellVersion?.eventLogId && data.eventLogId && data.eventLogId !== this.shellVersion.eventLogId) {
          throw new Error('会话记录和列表属于不同的 Studio 日志，正在重新读取')
        }
        if (!acceptSnapshot(this.feedVersion,data)) throw new Error('Studio 返回了较早的会话记录，等待重新同步')
        this.feedVersion = data
        await this.confirmPendingFromHistory(id,data.localUserMessageIds)
        if (run !== this.epoch) return
        const initial = !this.loaded
        const follow = this.newest
        if ((data.snapshotSequence ?? -1) >= this.overlaySequence) this.lines = data.lines
        this.runtimeRequests = data.runtimeRequests
        this.queued = data.queued
        const requestId = t.pendingRuntimeRequest?.id || ''
        if (requestId !== this.actionRequest) {
          this.actionRequest = requestId
          this.answerDrafts = []
        }
        this.limited = data.limited
        this.version = t.updatedAt
        this.loaded = true
        const saved = this.positions.get(id)
        setTimeout(() => {
          if (run !== this.epoch || !this.lines.length) return
          if (initial && saved !== undefined) this.scroll.scrollToIndex(Math.min(saved,this.lines.length-1))
          else if (follow) this.scroll.scrollEdge(Edge.Bottom)
        },80)
      }
      this.retries = 0
      this.offline = ''
      this.connecting = false
      this.watchServer(shell,id)
      if (this.catalogSession !== session) this.loadCatalog()
      if (id && t && this.loaded && this.visitThread === id && this.environment?.capabilities?.threadVisitedTracking) {
        this.visitThread = ''
        const command: Command = {type:'thread.visit',commandId:util.generateRandomUUID(),threadId:id,
          createdBy:'user',creationSource:'mobile',opened:true,visitedAt:new Date().toISOString()}
        dispatch(session,command).catch(() => {})
      }
    } catch (e) {
      if (run !== this.epoch) return
      this.retries++
      this.connecting = false
      this.closeStreams()
      this.offline = (e as Error).message || '连接异常，稍后自动重试'
      if (this.allHistory) { this.allHistory = false; this.feedback = '完整记录未能载入，保留最近消息' }
    } finally {
      if (run === this.epoch) {
        this.refreshing = false
        const focused = this.thread()
        const delay = this.retries ? Math.min(30000, 3000*Math.pow(2, Math.min(4,this.retries-1))) :
          (focused && busy(focused) ? 3500 : 12000)
        if (this.active && this.screen === 'desk') {
          if (this.streamDirty && !this.retries) this.invalidateSnapshot()
          this.timer = setTimeout(() => this.sync(false),delay)
        }
      }
    }
  }
  resetRuntime(): void {
    this.runtimeRequests = []
    this.answerDrafts = []
    this.actionRequest = ''
    this.expandedDiff = ''
    this.queued = []
    this.queueExpanded = false
    this.editQueuedId = ''
    this.editQueuedText = ''
    this.editQueuedOriginal = ''
  }
  pendingRuntime(row: TimelineEntry): boolean {
    const summary = this.thread()?.pendingRuntimeRequest
    return !!summary?.id && row.ownMessage && row.originThread === this.current && row.requestId === summary.id &&
      this.runtimeRequests.some((request: RuntimeRequest) => request.id === summary.id && request.status === 'pending' &&
        (request.responseCapability?.type === 'live' || request.responseCapability?.type === 'message'))
  }
  answerValues(id: string): string[] {
    return this.answerDrafts.find((draft: AnswerDraft) => draft.id === id)?.values ?? []
  }
  changeAnswer(question: InputQuestion, value: string, toggle: boolean = false): void {
    const prior = this.answerValues(question.id)
    const values = toggle && question.multiSelect ?
      (prior.includes(value) ? prior.filter((entry: string) => entry !== value) : [...prior,value]) :
      (value.trim() ? [value] : [])
    this.answerDrafts = [...this.answerDrafts.filter((draft: AnswerDraft) => draft.id !== question.id),
      {id:question.id,values:values}]
  }
  canAnswer(row: TimelineEntry): boolean {
    return this.pendingRuntime(row) && !this.pending && !this.offline && !!this.environment &&
      this.actionUnconfirmed !== row.requestId && (row.questions ?? []).every((question: InputQuestion) => {
        const values = this.answerValues(question.id)
        return (!values.length && question.required === false) || values.length >= (question.minSelections ?? 1)
      })
  }
  approvalChoices(row: TimelineEntry): ApprovalOption[] {
    const defaults: ApprovalOption[] = [{decision:'accept',label:'允许一次'},{decision:'decline',label:'拒绝'}]
    return (row.options ?? defaults).filter((option: ApprovalOption) =>
      ['accept','acceptForSession','acceptAlways','decline','cancel'].includes(option.decision))
  }
  confirmRuntime(row: TimelineEntry, title: string, decision?: string): void {
    if (!this.canAnswer(row) || !row.requestId) return
    const thread = this.current
    const answers: Record<string,string|string[]> = {}
    for (const question of row.questions ?? []) {
      if (['__proto__','constructor','prototype'].includes(question.id)) return
      const values = this.answerValues(question.id)
      if (values.length) answers[question.id] = question.multiSelect ? values : values[0]
    }
    const command: Command = {
      type:'runtime-request.respond', commandId:util.generateRandomUUID(), threadId:thread,
      requestId:row.requestId, createdBy:'user', creationSource:'mobile',
      decision:decision, answers:decision ? undefined : answers
    }
    this.confirmThreadControl(command,title,row.text)
  }
  confirmStop(): void {
    const thread = this.thread()
    if (!thread?.activeRunId || thread.latestRunStopRequested || this.pending || this.offline ||
        !this.environment?.capabilities?.threadStop || this.actionUnconfirmed === thread.activeRunId) return
    const command: Command = {type:'run.interrupt', commandId:util.generateRandomUUID(), threadId:thread.id,
      runId:thread.activeRunId,createdBy:'user',creationSource:'mobile'}
    this.confirmThreadControl(command,'请求停止当前运行',thread.title)
  }
  editQueue(row: QueuedRun): void {
    if (row.text === undefined) return
    this.editQueuedId = row.id
    this.editQueuedOriginal = row.text
    this.editQueuedText = row.text
  }
  queueControl(row: QueuedRun, type: string, label: string): void {
    if (type === 'queued-run.edit' && (row.id !== this.editQueuedId || !this.editQueuedText.trim())) return
    const command: Command = {type:type, commandId:util.generateRandomUUID(), threadId:this.current,
      runId:row.id,createdBy:'user',creationSource:'mobile',
      text:type === 'queued-run.edit' ? this.editQueuedText : undefined}
    this.confirmThreadControl(command,label,row.text ?? '')
  }
  confirmThreadControl(command: Command, title: string, description: string): void {
    this.getUIContext().showAlertDialog({
      title:title, message:description.slice(0,600),
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'确认',action:() => { this.sendThreadControl(command) }}
    })
  }
  async sendThreadControl(command: Command): Promise<void> {
    const target = command.requestId || command.runId || ''
    if (!target || this.pending || this.offline || !this.active || command.threadId !== this.current ||
        this.actionUnconfirmed === target) return
    const session = this.session
    this.pending = true
    let sent = false
    try {
      await describe(session)
      const shell = await fetchShell(session)
      const fresh = shell.threads.find((row: Thread) => row.id === command.threadId && !row.archivedAt && !row.deletedAt)
      if (!fresh || !acceptSnapshot(this.shellVersion,shell)) throw new Error('会话状态已改变，请刷新')
      if (command.requestId) {
        const summary = fresh.pendingRuntimeRequest
        const data = await fetchFeed(session,command.threadId,false)
        const runtime = data.runtimeRequests.find((row: RuntimeRequest) => row.id === command.requestId)
        const expectedKind = command.decision ? isApproval(summary?.kind || '') : summary?.kind === 'user_input'
        if (!expectedKind || summary?.id !== command.requestId || runtime?.status !== 'pending' ||
            !['live','message'].includes(runtime.responseCapability?.type || '') ||
            (data.eventLogId && shell.eventLogId && data.eventLogId !== shell.eventLogId)) {
          throw new Error('请求已处理、失效或当前连接不能答复')
        }
      } else if (command.type.startsWith('queued-run.')) {
        const data = await fetchFeed(session,command.threadId,false)
        const queued = data.queued.find((row: QueuedRun) => row.id === command.runId)
        if (!queued || (command.type === 'queued-run.edit' &&
          (queued.text !== this.editQueuedOriginal || this.editQueuedId !== queued.id))) {
          throw new Error('队列或消息已改变，请刷新后重试')
        }
      } else if (fresh.activeRunId !== command.runId || fresh.latestRunStopRequested) {
        throw new Error('活动运行已改变，请刷新')
      }
      if (session !== this.session || !this.active || command.threadId !== this.current) return
      sent = true
      await dispatch(session,command)
      if (!command.type.startsWith('queued-run.')) this.actionUnconfirmed = target
      if (command.type === 'queued-run.edit') this.editQueuedId = ''
      this.feedback = command.type === 'run.interrupt' ? 'Studio 已收到停止请求，等待运行结果' : 'Studio 已收到操作'
    } catch (e) {
      if (sent && !(e instanceof CommandRejected)) {
        this.actionUnconfirmed = target
        this.feedback = '操作尚未取得回执，请核对 Studio 当前状态'
      } else this.feedback = (e as Error).message
    } finally {
      this.pending = false
      this.sync()
    }
  }
  clearWorkSummary(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    const summary: WorkSummary = {active:0,needsYou:0,timestamp:0,refreshLabel:'在应用中同步'}
    updateWorkSummary(context,summary).catch(() => {})
  }
  publishWorkSummary(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    const threads = visible({projects:this.projects,threads:this.threads},'','')
    const summary: WorkSummary = {
      active:threads.filter((thread: Thread) => busy(thread)).length,
      needsYou:threads.filter((thread: Thread) => !!thread.pendingRuntimeRequest || !!thread.pendingGuestMessageCount).length,
      timestamp:Date.now(),refreshLabel:new Date().toLocaleString()
    }
    updateWorkSummary(context,summary).catch(() => {})
  }
  async toggleReminders(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    if (this.reminders) {
      this.reminders = false
      await cancelReminder()
    } else {
      try { this.reminders = await askNotifications(context) } catch (e) { this.reminders = false }
      if (!this.reminders) this.feedback = '系统通知权限尚未开启'
    }
    await this.saveSettings()
  }
  publishReminder(thread: Thread,isRequest: boolean): void {
    const session = this.session
    if (!this.reminders || !this.active || !session.workspaceKey || !session.environmentId) return
    const route: ReminderRoute = {workspaceKey:session.workspaceKey,environmentId:session.environmentId,
      threadId:thread.id,expiresAt:Date.now()+30*60*1000}
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    notifyLocally(context,JSON.stringify(route),isRequest,
      () => this.active && this.reminders && session === this.session).catch(() => {})
  }
  openReminder(): boolean {
    const value = AppStorage.get<string>(reminderKey)
    if (!value || this.pending) return false
    AppStorage.set(reminderKey,'')
    try {
      const route = JSON.parse(value) as ReminderRoute
      if (route.workspaceKey !== this.session.workspaceKey || route.environmentId !== this.session.environmentId ||
        !Number.isFinite(route.expiresAt) || route.expiresAt <= Date.now()) return false
      if (!this.threads.some((thread: Thread) => thread.id === route.threadId && !thread.archivedAt && !thread.deletedAt)) {
        this.feedback = '此提醒对应的会话已不可用'
        return false
      }
      if (this.current !== route.threadId) {
        this.open(route.threadId)
        return true
      }
    } catch (e) {}
    return false
  }
  async loadCatalog(): Promise<void> {
    const session = this.session
    this.catalogSession = session
    const query: CatalogQuery = {}
    try {
      const snapshot = await studioRead(session,'server.getConfig',query) as StudioCatalog
      if (this.session !== session || !this.active) return
      if (snapshot.environment?.environmentId !== session.environmentId || !Array.isArray(snapshot.providers)) {
        throw new Error('Studio 目录与当前连接不匹配')
      }
      this.studioProviders = snapshot.providers
      this.pastedFiles = snapshot.pastedSecretFiles === true
      this.catalogError = ''
    } catch (e) {
      if (this.session === session) this.catalogError = 'Studio 未向当前连接提供目录'
    }
  }
  threadProvider(): ProviderCatalog | undefined {
    return this.studioProviders.find((provider: ProviderCatalog) => provider.instanceId === this.thread()?.modelSelection?.instanceId)
  }
  setThreadPreference(field: string,value: string,model?: Model): void {
    const thread = this.thread()
    if (!thread || busy(thread) || this.pending || this.offline) return
    const message: Command = {type:field,commandId:util.generateRandomUUID(),threadId:thread.id,
      createdBy:'user',creationSource:'mobile'}
    if (field === 'thread.model-selection.set' && model) message.modelSelection = model
    else if (field === 'thread.interaction-mode.set' && ['default','plan'].includes(value)) message.interactionMode = value
    else if (field === 'thread.runtime-mode.set' && this.threadProvider()?.supportedRuntimeModes?.includes(value)) {
      message.runtimeMode = value
    } else return
    this.getUIContext().showAlertDialog({title:'修改会话设置',message:model?.model || value,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'确认',action:() => { this.updateThread(message,thread) }}})
  }
  connectionPhase(): string {
    if (this.offline) return this.refreshing ? 'reconnecting' : 'offline'
    return this.connecting ? 'connecting' : ''
  }
  editThread(type: string,label: string,value?: string): void {
    if (this.pending || this.offline || !this.current) return
    const thread = this.thread()
    if (!thread) return
    const message: Command = {type:type,commandId:util.generateRandomUUID(),threadId:thread.id,
      createdBy:'user',creationSource:'mobile'}
    if (type === 'thread.snooze') message.snoozedUntil = new Date(Date.now()+60*60*1000).toISOString()
    if (type === 'thread.unsnooze' || type === 'thread.unsettle') message.reason = 'user'
    if (type === 'thread.metadata.update') {
      if (!value?.trim() || value.trim() === thread.title) return
      message.title = value.trim()
    }
    if (type === 'thread.archive') {
      this.getUIContext().showAlertDialog({title:label,message:thread.title,
        primaryButton:{value:'返回',action:() => {}},
        secondaryButton:{value:'确认',action:() => { this.updateThread(message,thread) }}})
    } else this.updateThread(message,thread)
  }
  async updateThread(message: Command, expected: Thread): Promise<void> {
    const session = this.session
    if (!this.active || this.pending || this.current !== expected.id) return
    this.pending = true
    try {
      await describe(session)
      const snapshot = await fetchShell(session)
      const fresh = snapshot.threads.find((row: Thread) => row.id === expected.id && !row.deletedAt && !row.archivedAt)
      if (!fresh || !acceptSnapshot(this.shellVersion,snapshot) || this.session !== session ||
          !this.active || message.threadId !== this.current ||
          (message.type === 'thread.metadata.update' && fresh.title !== expected.title) ||
          (message.type.endsWith('.set') && busy(fresh))) {
        throw new Error('会话状态已改变，请刷新后重试')
      }
      await dispatch(session,message)
      this.feedback = 'Studio 已确认会话修改'
    } catch (e) { this.feedback = (e as Error).message }
    finally { this.pending = false; this.sync() }
  }
  openArchive(): void {
    this.epoch++
    this.refreshing = false
    clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'archive'
    this.archiveId = ''
    this.archiveLines = []
    this.readArchive()
  }
  async readArchive(id: string = ''): Promise<void> {
    const session = this.session
    const generation = ++this.archiveRevision
    this.archiveError = ''
    this.archiveBusy = true
    this.archiveId = id
    this.archiveLines = []
    const opts: ArchiveOptions = {compactShell:false}
    try {
      if (id) {
        const data = await fetchFeed(session,id,true)
        if (generation === this.archiveRevision) this.archiveLines = data.lines
      } else {
        const archive = await studioRead(session,'orchestration.getArchivedShellSnapshot',opts) as ArchiveSnapshot
        if (!Array.isArray(archive.threads)) throw new Error('Studio 未返回归档列表')
        if (generation === this.archiveRevision) this.archived = archive.threads
      }
    } catch (e) {
      if (generation === this.archiveRevision) this.archiveError = '当前连接无法读取此归档记录'
    } finally { if (generation === this.archiveRevision) this.archiveBusy = false }
  }
  backArchive(): void {
    if (this.archiveBusy && this.pending) return
    if (this.archiveId) this.readArchive()
    else {
      this.archiveRevision++
      this.archived = []
      this.archiveLines = []
      this.screen = 'desk'
      this.sync()
    }
  }
  async unarchive(): Promise<void> {
    const id = this.archiveId
    if (!id || !this.active || this.archiveBusy || this.pending) return
    const session = this.session
    this.pending = true
    this.archiveBusy = true
    try {
      const options: ArchiveOptions = {compactShell:false}
      const archive = await studioRead(session,'orchestration.getArchivedShellSnapshot',options) as ArchiveSnapshot
      if (session !== this.session || this.archiveId !== id || !this.active ||
          !archive.threads.some((row: Thread) => row.id === id)) throw new Error('此会话已不在归档中')
      const command: Command = {type:'thread.unarchive',commandId:util.generateRandomUUID(),threadId:id,
        createdBy:'user',creationSource:'mobile'}
      await dispatch(session,command)
      this.pending = false
      this.archiveId = ''
      this.backArchive()
      this.feedback = 'Studio 已恢复会话'
      this.open(id)
    } catch (e) { this.archiveError = (e as Error).message }
    finally { this.pending = false; this.archiveBusy = false }
  }
  openWorkspace(projectId: string): void {
    const project = this.projects.find((row: Project) => row.id === projectId)
    if (!project?.workspaceRoot || this.offline || this.pending) return
    this.workspaceProject = project
    this.epoch++
    this.refreshing = false
    clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'workspace'
  }
  closeWorkspace(): void {
    this.workspaceProject = undefined
    this.screen = 'desk'
    this.sync()
  }
  enterWorkflows(id: string = ''): void {
    clearTimeout(this.timer)
    this.epoch++
    this.refreshing = false
    this.closeStreams()
    this.screen = 'workflows'
    this.workflowList = undefined
    this.workflowSearch = ''
    this.selectWorkflow(id)
    this.watchWorkflows()
  }
  leaveWorkflows(): void {
    this.stopWorkflow?.()
    this.stopWorkflow = undefined
    this.workflowGeneration++
    this.workflowList = undefined
    this.workflowRun = undefined
    this.screen = 'desk'
    this.sync()
  }
  watchWorkflows(): void {
    if (this.stopWorkflow || !this.active) return
    this.workflowError = ''
    const options: WorkflowSubscription = { changes:false }
    this.stopWorkflow = subscribe(this.session,'workflows.subscribe',options,(value: Object) => {
      const snapshot = value as WorkflowSnapshot
      if (!Array.isArray(snapshot.runs) || !Array.isArray(snapshot.questions) || !Array.isArray(snapshot.workflows)) return
      this.workflowList = snapshot
      if (this.workflowId) this.readWorkflow()
    },() => {
      this.stopWorkflow = undefined
      this.workflowError = '工作流连接已关闭，请检查 Studio 权限或重连'
    })
    if (this.workflowId) this.readWorkflow()
  }
  selectWorkflow(id: string): void {
    this.workflowGeneration++
    this.workflowId = id
    this.workflowRun = undefined
    this.workflowReason = ''
    if (id) this.readWorkflow()
  }
  async readWorkflow(): Promise<void> {
    const id = this.workflowId
    const generation = ++this.workflowGeneration
    try {
      const detail = await workflowDetail(this.session,id)
      if (generation === this.workflowGeneration && this.screen === 'workflows') {
        this.workflowRun = detail
        if (this.stopWorkflow) this.workflowError = ''
      }
    } catch (e) {
      if (generation === this.workflowGeneration) this.workflowError = (e as Error).message
    }
  }
  workflowQuestions(): WorkflowQuestion[] {
    const detail = this.workflowRun
    if (!detail) return []
    return detail.questions ?? this.workflowList?.questions.filter((question: WorkflowQuestion) => question.runId === detail.run.runId) ?? []
  }
  workflowRows(): WorkflowRun[] {
    const query = this.workflowSearch.trim().toLowerCase()
    return (this.workflowList?.runs ?? []).filter((run: WorkflowRun) =>
      !query || [run.title,run.workflow,workflowLabel(run.status),run.detail || ''].join(' ').toLowerCase().includes(query))
  }
  workflowResult(result?: Object): string {
    if (result === undefined || result === null) return ''
    const text = typeof result === 'string' ? result : JSON.stringify(result)
    return text.length > 6000 ? text.slice(0,6000) + '\n〔结果已截断〕' : text
  }
  confirmWorkflow(method: string, title: string, question?: WorkflowQuestion, choice?: WorkflowChoice): void {
    const id = this.workflowId
    const reason = this.workflowReason.trim()
    if (!id || !this.stopWorkflow || this.workflowSaving || this.workflowUnconfirmed === id ||
        (choice?.requireReason && !reason)) return
    this.getUIContext().showAlertDialog({
      title:title, message:this.workflowRun?.run.title || id,
      primaryButton:{value:'返回', action:() => {}},
      secondaryButton:{value:'确认', action:() => { this.changeWorkflow(id,method,reason,question,choice) }}
    })
  }
  async changeWorkflow(id: string, method: string, reason: string, question?: WorkflowQuestion,
    choice?: WorkflowChoice): Promise<void> {
    if (this.workflowSaving || !this.stopWorkflow || this.workflowId !== id || this.workflowUnconfirmed === id) return
    const session = this.session
    this.workflowSaving = true
    let sent = false
    try {
      const current = await workflowDetail(session,id)
      if (!this.active || this.session !== session || this.workflowId !== id || this.screen !== 'workflows') return
      const payload: WorkflowAction = {runId:id}
      if (method === 'workflows.answer' && question && choice) {
        const questions = current.questions ?? this.workflowList?.questions ?? []
        const active = questions.find((row: WorkflowQuestion) =>
          row.runId === id && row.name === question.name && row.askedAt === question.askedAt)
        const option = active && workflowChoices(active).find((row: WorkflowChoice) => row.value === choice.value)
        if (!option || (option.requireReason && !reason)) throw new Error('问题或选项已改变，请刷新后查看')
        payload.name = question.name
        payload.choice = choice.value
        if (reason) payload.reason = reason
      } else if (method === 'workflows.resume') {
        if (current.run.retired || current.run.status !== 'paused') throw new Error('此运行当前无法恢复')
      } else if (method === 'workflows.cancel') {
        if (!['running','waiting','paused'].includes(current.run.status)) throw new Error('此运行已结束')
      } else return
      sent = true
      await workflowOperation(session,method,payload)
      this.workflowReason = ''
      this.workflowError = ''
    } catch (e) {
      if (sent && !(e instanceof CommandRejected)) {
        this.workflowUnconfirmed = id
        this.workflowError = '尚未取得工作流回执，请在 Studio 核对实际结果'
      } else this.workflowError = (e as Error).message
    } finally {
      this.workflowSaving = false
      if (this.workflowId === id && this.screen === 'workflows') this.readWorkflow()
    }
  }
  async addChat(): Promise<void> {
    if (this.pending || !this.newProjectId || this.offline) return
    const model = this.models()[this.selectedModel]
    if (!model || !this.projects.some((p: Project) => p.id === this.newProjectId)) return
    this.pending = true
    const id = util.generateRandomUUID()
    const projectId = this.newProjectId
    try {
      await dispatch(this.session,createThread(id,util.generateRandomUUID(),projectId,this.title.trim() || '新会话',model))
      this.pending = false
      this.creating = false
      this.title = ''; this.search = ''; this.filterId = projectId; this.listScope = 0
      this.open(id)
    } catch (e) { this.feedback = (e as Error).message }
    finally { this.pending = false }
  }
  insert(text: string): void {
    if (this.pending) return
    this.saveDraft(this.draft ? this.draft + '\n' + text : text)
  }
  @Builder
  actions() {
    Menu() {
      MenuItem({content:'从相册添加图片'}).onClick(() => this.pick())
      if (this.pastedFiles) {
        MenuItem({content:'安全附加秘密'}).enabled(!this.heldSend).onClick(() => this.openSecret())
      }
      if (this.environment?.capabilities?.fileAttachments?.maxUploadBytes) {
        MenuItem({content:'从文件添加附件'}).onClick(() => this.pick(true))
      }
      MenuItem({content:'打开系统输入法设置'}).onClick(() => this.chooseKeyboard())
      ForEach(this.threadProvider()?.slashCommands ?? [],(command: CatalogCommand) => {
        if (command.name) MenuItem({content:command.name.startsWith('/') ? command.name : '/' + command.name})
          .onClick(() => this.insert(command.name.startsWith('/') ? command.name : '/' + command.name))
      },(command: CatalogCommand) => command.name)
      MenuItem({content:'询问进度'}).onClick(() => this.insert('目前进展如何？有哪些问题需要我决定？'))
      MenuItem({content:'继续工作'}).onClick(() => this.insert('请在原有授权范围内继续，完成后告诉我结果。'))
      MenuItem({content:'核对结果'}).onClick(() => this.insert('请复核刚才的结果，列出实测证据和没有验证的部分。'))
    }
  }
  showAttachment(picture?: Photo): void {
    this.photoUri = picture?.uri || ''
    this.attachmentImage = picture?.info.type === 'image'
    this.attachmentName = picture?.info.name || ''
  }
  async pick(document: boolean = false): Promise<void> {
    const id = this.current
    const session = this.session
    try {
      if (this.heldSend) return
      const maxBytes = this.environment?.capabilities?.fileAttachments?.maxUploadBytes || 0
      if (document && !maxBytes) return
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      const picture = document ? await chooseDocument(context,Math.min(maxBytes,50*1024*1024)) : await choose()
      if (picture && id === this.current && session === this.session) {
        this.photos.set(id,picture)
        this.showAttachment(picture)
        this.feedback = '附件将在发送时上传'
      }
    } catch (e) {
      const msg = (e as Error).message
      this.feedback = msg.startsWith('请') ? msg : '无法读取附件，请重新选择'
    }
  }
  async saveAttachment(info: PhotoInfo): Promise<void> {
    if (this.savingAttachment || this.offline || !this.active) return
    const session = this.session
    const thread = this.current
    this.savingAttachment = true
    try {
      const data = await downloadAttachment(session,info)
      if (!this.active || session !== this.session || this.current !== thread) return
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      if (await saveDocument(context,info.name,data)) this.feedback = '附件已保存到所选位置'
    } catch (e) { this.feedback = '附件无法保存，请检查 Studio 权限与设备存储' }
    finally { this.savingAttachment = false }
  }
  pendingKey(threadId: string, workspaceKey: string): string {
    return 'send:' + encodeURIComponent(workspaceKey) + ':' + encodeURIComponent(threadId)
  }
  draftKey(threadId: string): string {
    return 'draft:' + encodeURIComponent(this.session.workspaceKey || '') + ':' + encodeURIComponent(threadId)
  }
  readDraft(threadId: string): string {
    if (!threadId || !this.session.workspaceKey) return ''
    try { return this.drafts.get(threadId) ?? String(this.prefs?.getSync(this.draftKey(threadId),'') ?? '') }
    catch (e) { return this.drafts.get(threadId) ?? '' }
  }
  saveDraft(value: string): void {
    const threadId = this.current
    if (!threadId || this.draft === value || this.heldSend) return
    this.feedback = ''
    this.draft = value
    this.drafts.set(threadId,value)
    try {
      this.prefs?.putSync(this.draftKey(threadId),value)
      this.prefs?.flush().catch(() => { this.feedback = '本次草稿还未保存到设备' })
    } catch (e) { this.feedback = '本次草稿还未保存到设备' }
  }
  pendingSend(threadId: string): PendingSend | undefined {
    const workspaceKey = this.session.workspaceKey
    if (!threadId || !workspaceKey || !this.prefs) return undefined
    const raw = this.prefs.getSync(this.pendingKey(threadId,workspaceKey),'') as string
    if (!raw) return undefined
    try { return JSON.parse(raw) as PendingSend } catch (e) {
      return {workspaceKey:workspaceKey,threadId:threadId,commandId:'',messageId:''}
    }
  }
  async clearPending(record: PendingSend, accepted: boolean = false): Promise<void> {
    const prefs = this.prefs
    if (!prefs || this.pendingSend(record.threadId)?.commandId !== record.commandId ||
        record.workspaceKey !== this.session.workspaceKey) return
    const key = this.pendingKey(record.threadId,record.workspaceKey)
    const draftKey = this.draftKey(record.threadId)
    const draft = this.readDraft(record.threadId)
    try {
      if (accepted) prefs.deleteSync(draftKey)
      prefs.deleteSync(key)
      await prefs.flush()
    }
    catch (e) {
      prefs.putSync(key,JSON.stringify(record))
      if (accepted) prefs.putSync(draftKey,draft)
      throw new Error('Studio 结果已取得，但手机无法保存回执，请刷新')
    }
    if (this.session.workspaceKey === record.workspaceKey && this.current === record.threadId) this.heldSend = false
  }
  acceptedSend(threadId: string): void {
    this.photos.delete(threadId)
    this.showAttachment(undefined)
    this.drafts.delete(threadId)
    this.draft = ''
    this.newest = true
    this.positions.delete(threadId)
    this.feedback = 'Studio 已收到指令'
  }
  async confirmPendingFromHistory(threadId: string, ids: string[]): Promise<void> {
    if (this.pending) return
    const record = this.pendingSend(threadId)
    if (!record || !record.messageId) return
    if (!ids.some((id: string) => matchesSend(record,this.session.workspaceKey || '',threadId,id,true))) return
    await this.clearPending(record,true)
    if (this.current === threadId && this.session.workspaceKey === record.workspaceKey) this.acceptedSend(threadId)
  }
  async send(queue: boolean = false): Promise<void> {
    const t = this.thread()
    const session = this.session
    const workspaceKey = session.workspaceKey
    const prefs = this.prefs
    if (!t || !this.canSend() || !workspaceKey || !prefs || (queue && !t.activeRunId)) return
    this.pending = true
    this.feedback = ''
    this.getUIContext().getFocusController().clearFocus()
    const messageId = util.generateRandomUUID()
    const commandId = util.generateRandomUUID()
    const cmd = queue ? queueText(t.id,commandId,messageId,this.draft) :
      sendText(t.id,commandId,messageId,this.draft,t.activeRunId || '')
    const record: PendingSend = { workspaceKey:workspaceKey, threadId:t.id, commandId:cmd.commandId, messageId:messageId }
    const key = this.pendingKey(t.id,workspaceKey)
    this.heldSend = true
    try {
      prefs.putSync(key,JSON.stringify(record))
      await prefs.flush()
    } catch (e) {
      // No upload or command was attempted. Restore writable composer state.
      prefs.deleteSync(key)
      this.heldSend = false
      this.pending = false
      this.feedback = '手机无法保存待发送记录，尚未发送'
      return
    }
    let dispatchStarted = false
    try {
      const shell = await fetchShell(session)
      const latest = shell.threads.find((row: Thread) => row.id === t.id && row.projectId === t.projectId)
      if (session !== this.session || this.current !== t.id || !this.active ||
          !acceptSnapshot(this.shellVersion,shell) || !latest || latest.archivedAt || latest.deletedAt ||
          latest.pendingRuntimeRequest || (latest.activeRunId || '') !== (t.activeRunId || '') ||
          (!latest.activeRunId && busy(latest))) {
        throw new Error('会话或活动运行已改变，请刷新后再发送')
      }
      const photo = this.photos.get(t.id)
      if (photo) {
        this.feedback = '正在上传附件…'
        cmd.attachments = [await uploadPhoto(session,photo.info,photo.bytes)]
      }
      if (session !== this.session || !this.active) throw new Error('应用状态已改变，尚未发送指令')
      dispatchStarted = true
      await dispatch(session,cmd)
      await this.clearPending(record,true)
      if (session === this.session && this.current === t.id) this.acceptedSend(t.id)
    } catch (e) {
      if (!dispatchStarted || e instanceof CommandRejected) {
        try { await this.clearPending(record) } catch (storageError) {
          this.feedback = (storageError as Error).message
          this.pending = false
          this.sync()
          return
        }
        this.feedback = (e as Error).message
      } else this.feedback = '发送结果尚未确认，刷新后将按同一消息核对。'
    } finally { this.pending = false; this.sync() }
  }
  canSend(): boolean {
    const t = this.thread()
    return !!t && !!this.prefs && !this.pending && !this.heldSend && !this.offline && this.loaded &&
      !!this.draft.trim() && rank(t) !== 0 && (!busy(t) || !!t.activeRunId)
  }

  startNew(): void {
    this.newProjectId = this.thread()?.projectId || this.filterId ||
      (this.projects.length === 1 ? this.projects[0].id : '')
    this.getUIContext().getFocusController().clearFocus()
    this.selectedModel = 0
    this.addMode = this.projects.length ? 'thread' : 'project'
    if (this.addMode === 'project' && !this.folderPath) this.browse('~/')
    this.feedback = ''
    this.creating = true
  }

  closeNew(): void {
    this.getUIContext().getFocusController().clearFocus()
    this.creating = false
    this.feedback = ''
  }
  beginPairUpdate(): void {
    this.updatingPair = true
    this.link = ''; this.authError = ''
    this.epoch++; clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'pair'
  }
  cancelPairUpdate(): void {
    this.updatingPair = false
    this.link = ''; this.authError = ''
    this.screen = 'desk'
    this.sync()
  }
  async browse(path: string): Promise<void> {
    const request = ++this.folderRequest
    this.folderLoading = true
    this.folderError = ''
    this.feedback = ''
    this.makeFolder = false
    this.folderName = ''
    try {
      const listing = await fetchFolders(this.session, path)
      if (request !== this.folderRequest) return
      this.folderPath = listing.parentPath
      this.folderEntries = listing.entries.filter((folder: Folder) => !folder.name.startsWith('.'))
    } catch (e) {
      if (request === this.folderRequest) this.folderError = (e as Error).message
    } finally {
      if (request === this.folderRequest) this.folderLoading = false
    }
  }
  backFolder(): void {
    const index = this.folderPath.lastIndexOf('/')
    this.browse(index > 0 ? this.folderPath.slice(0, index) : '/')
  }
  folderAlreadyAdded(): boolean {
    return this.projects.some((p: Project) => p.workspaceRoot === this.folderPath)
  }
  async createProject(): Promise<void> {
    if (this.pending || !this.folderPath || this.offline || this.folderLoading || this.folderError) return
    const name = this.folderName.trim()
    if (this.makeFolder && (!name || name === '.' || name === '..' || name.includes('/') ||
      this.folderEntries.some((folder: Folder) => folder.name === name))) {
      this.feedback = '请使用当前目录中尚不存在的文件夹名称'
      return
    }
    if (!this.makeFolder && this.folderAlreadyAdded()) return
    this.feedback = ''
    try {
      const path = this.makeFolder ? (this.folderPath === '/' ? '' : this.folderPath) + '/' + name : this.folderPath
      const command = projectCreate(util.generateRandomUUID(), util.generateRandomUUID(), path, '', this.makeFolder)
      this.pending = true
      this.getUIContext().getFocusController().clearFocus()
      const project = await addProject(this.session, command)
      if (!this.projects.some((p: Project) => p.id === project.id)) this.projects = [...this.projects, project]
      this.newProjectId = project.id
      this.selectedModel = 0
      this.folderName = ''
      this.makeFolder = false
      this.addMode = 'thread'
      this.feedback = '项目已添加。现在可以在这里新建会话'
      this.sync()
    } catch (e) { this.feedback = (e as Error).message }
    finally { this.pending = false }
  }
  async chooseKeyboard(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      await context.startAbility({
        bundleName: 'com.huawei.hmos.settings',
        abilityName: 'com.huawei.hmos.settings.MainAbility',
        uri: 'set_input'
      })
    } catch (e) {
      this.getUIContext().showAlertDialog({
        title: '系统输入法',
        message: '在手机「设置」里搜索“输入法”，选择系统支持的键盘，然后回到 T3 Pocket。',
        confirm: { value: '知道了', action: () => {} }
      })
    }
  }
  async loadMcp(): Promise<void> {
    if (this.mcpLoading) return
    this.mcpLoading = true
    this.mcpError = ''
    const session = this.session
    try {
      const result = await fetchMcp(session)
      if (this.session === session) this.mcp = result
    }
    catch (e) { if (this.session === session) { this.mcp = undefined; this.mcpError = (e as Error).message } }
    finally { this.mcpLoading = false }
  }
  mcpStatus(server: McpServer): string {
    if (server.unavailable || server.signIn === 'unreachable') return '不可用'
    if (server.signIn === 'signed-in') return '已登录'
    if (server.signIn === 'signed-out') return '待登录'
    return '无需登录'
  }
  async openOfficial(path: string = '/'): Promise<void> {
    if (!/^https:\/\/[a-zA-Z0-9.-]+(:[0-9]{1,5})?$/.test(this.origin)) return
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      await context.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: this.origin + path
      })
    } catch (e) {
      this.feedback = '无法打开浏览器，请从连接设置复制地址'
    }
  }

  @Builder
  icon(symbol: string, name: string, action: () => void, enabled: boolean = true) {
    Button(symbol, { type: ButtonType.Normal })
      .width(44).height(44).padding(0).borderRadius(12).fontSize(23)
      .backgroundColor(Color.Transparent).fontColor(ink).accessibilityText(name)
      .enabled(enabled).onClick(action)
  }

  @Builder
  connectView() {
    Scroll() {
      Column({ space: 16 }) {
        Image($r('app.media.foreground')).width(56).height(56).backgroundColor('#202028').borderRadius(15)
        Text('T3 Pocket').fontSize(30).fontWeight(FontWeight.Bold).fontColor(ink)
        Text(this.updatingPair ? '更新 Studio 连接' : '连接 Mac Studio').fontSize(17).fontColor(grey)
        Button('扫描配对码').height(48).width('100%').backgroundColor(accent).fontColor(onAccent)
          .enabled(!this.busyAuth).onClick(() => this.scan())
        TextInput({ placeholder: '或粘贴 HTTPS 配对链接', text: this.link }).type(InputType.Password)
          .showPasswordIcon(false).height(48).enterKeyType(EnterKeyType.Done)
          .fontColor(ink).backgroundColor(fill)
          .onSubmit(() => this.getUIContext().getFocusController().clearFocus())
          .onChange((value: string) => {
            const pasted = value.length - this.link.length > 10
            this.link = value
            if (pasted && this.host()) this.getUIContext().getFocusController().clearFocus()
          })
        if (this.link) {
          Text(this.host() || '链接格式应为 https://域名/pair#token=…').fontSize(13).fontColor(grey)
          Button(this.busyAuth ? '正在连接…' : '确认连接').height(46).width('100%')
            .backgroundColor(accent).fontColor(onAccent)
            .enabled(!!this.host() && !this.busyAuth).onClick(() => this.pair())
        }
        if (this.authError) { Text(this.authError).fontSize(14).fontColor(amber) }
        this.savedStudioLinks()
        if (this.updatingPair) {
          Button('保留现有连接').height(44).width('100%').fontColor(accent).backgroundColor(fill)
            .enabled(!this.busyAuth).onClick(() => this.cancelPairUpdate())
        }
        Text(this.updatingPair ? '在 Mac 打开「配对手机并开启目录浏览.command」，核对 cpolar 地址后扫码。' :
          '在 Mac 上运行「配对手机.command」获取二维码。仅连接你信任的 Studio。')
          .fontSize(13).lineHeight(21).fontColor(grey).textAlign(TextAlign.Center)
      }.padding({ top: 88, bottom: 30, left: 24, right: 24 }).constraintSize({ maxWidth: 420 }).width('100%')
    }.width('100%').height('100%').scrollBar(BarState.Off)
  }

  @Builder
  savedStudioLinks() {
    ForEach(this.savedStudios.filter((studio: SavedStudio) => studio.key !== this.session.workspaceKey),
      (studio: SavedStudio) => {
        Button(studio.origin).height(44).width('100%').fontColor(accent).backgroundColor(fill)
          .enabled(!this.busyAuth && !this.pending).onClick(() => this.switchStudio(studio.key))
      }, (studio: SavedStudio) => studio.key)
  }

  @Builder
  defaultMenu() {
    Menu() {
      MenuItem({ content: '自动（跟随项目）' }).selected(!this.defaultModel)
        .onClick(() => this.setDefault('', ''))
      ForEach(this.knownModels(), (m: Model) => {
        MenuItem({ content: m.model + ' · ' + m.instanceId })
          .selected(m.model === this.defaultModel && m.instanceId === this.defaultInstance)
          .onClick(() => this.setDefault(m.instanceId, m.model))
      }, (m: Model) => m.instanceId + ':' + m.model)
    }
  }

  @Builder
  settingLink(title: string, subtitle: string, action: () => void) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
        Text(subtitle).fontSize(13).fontColor(grey).lineHeight(19)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Text('›').fontSize(22).fontColor(grey)
    }.width('100%').padding(13).backgroundColor(fill).borderRadius(12).onClick(action)
  }

  @Builder
  appearanceOption(title: string, value: number) {
    Button(title, { type: ButtonType.Normal }).fontSize(14).height(40).layoutWeight(1).borderRadius(9)
      .fontColor(this.appearance === value ? accent : ink)
      .backgroundColor(this.appearance === value ? selected : fill)
      .onClick(() => { this.appearance = value; this.applyAppearance(); this.saveSettings() })
  }

  @Builder
  settingsView() {
    Column() {
      Row({ space: 6 }) {
        this.icon('‹', '返回会话', () => { this.screen = 'desk'; this.sync() })
        Text('设置').fontSize(21).fontWeight(FontWeight.Bold).fontColor(ink)
      }.width('100%').padding({ left: 8, right: 12, top: 6, bottom: 6 })
      Divider().color(line)
      Scroll() {
        Column({ space: 11 }) {
          Text('会话偏好').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey)
          Text('默认模型').fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
          Button(this.defaultModel ? this.defaultModel + ' ▾' : '自动（跟随项目） ▾')
            .height(43).width('100%').backgroundColor(fill).fontColor(accent).bindMenu(this.defaultMenu())
          Text('只用于从这台手机创建的新会话，也可以在创建前临时换模型。')
            .fontSize(12).fontColor(grey).lineHeight(18)
          Text('外观与布局').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey).margin({ top: 10 })
          Row({ space: 5 }) {
            this.appearanceOption('跟随系统', 0)
            this.appearanceOption('浅色', 1)
            this.appearanceOption('深色', 2)
          }.width('100%')
          Text('分栏宽度  ' + Math.round(this.sidebarWidth) + ' vp').fontSize(15).fontColor(ink)
          Slider({ value: this.sidebarWidth, min: 220, max: 460, step: 4 })
            .width('100%').selectedColor(accent)
            .onChange((value: number, mode: SliderChangeMode) => {
              this.sidebarWidth = value
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) this.saveSettings()
            })
          this.settingLink('系统输入法', '打开手机设置，查看或更换当前键盘', () => this.chooseKeyboard())
          this.settingLink(this.reminders ? '关闭本机工作提醒' : '开启本机工作提醒',
            '应用同步到待办或结果后，可显示系统通知。远程后台推送当前不可用。', () => this.toggleReminders())
          Text('Studio').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey).margin({ top: 8 })
          this.settingLink('刷新 Studio 模型与命令',this.catalogError || '读取已连接 Studio 的目录',() => this.loadCatalog())
          ForEach(this.studioProviders,(provider: ProviderCatalog) => {
            Text((provider.displayName || provider.instanceId) + ' · ' + provider.status)
              .fontSize(13).fontColor(grey).width('100%')
          },(provider: ProviderCatalog) => provider.instanceId + provider.status)
          this.settingLink('用量与限额', '在 T3 Code 查看实际用量、订阅额度和重置时间', () => this.openOfficial('/usage'))
          this.settingLink('MCP', '查看 Studio 网关已配置的连接', () => this.loadMcp())
          if (this.mcpLoading) { Text('正在读取 MCP…').fontSize(13).fontColor(grey) }
          if (this.mcpError) { Text(this.mcpError).fontSize(13).fontColor(amber) }
          if (this.mcp) {
            if (!this.mcp.enabled) { Text('Studio 的 MCP 网关未开启').fontSize(13).fontColor(grey) }
            if (!this.mcp.servers.length) { Text('网关没有列出服务器').fontSize(13).fontColor(grey) }
            ForEach(this.mcp.servers, (server: McpServer) => {
              Row() {
                Text(server.name).layoutWeight(1).fontSize(14).fontColor(ink)
                Text(this.mcpStatus(server)).fontSize(12).fontColor(grey)
              }.width('100%').padding({ left: 12, right: 12, top: 5, bottom: 5 })
            }, (server: McpServer) => server.name + server.signIn + server.unavailable)
          }
          if (this.mcp || this.mcpError) {
            this.settingLink('管理 MCP', '打开 T3 Code 的工具设置', () => this.openOfficial('/settings/tools'))
          }
          Column({ space: 6 }) {
            Text('Mac Studio').fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
            if (this.environment) {
              Text((this.environment.label || 'Studio') + ' · ' + (this.environment.serverVersion || '版本未知') +
                ' · 协议 ' + this.environment.orchestrationProtocolVersion).fontSize(13).fontColor(grey)
            }
            Text(this.offline || this.origin).fontSize(13).fontColor(grey).copyOption(CopyOptions.InApp)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(13).backgroundColor(fill).borderRadius(12)
          this.settingLink('打开 T3 Code 网页工作台', '完整查看 Studio 的会话与设置', () => this.openOfficial())
          this.settingLink('更新连接', '扫描现有或新的 Studio cpolar 配对码', () => this.beginPairUpdate())
          this.savedStudioLinks()
          Button('解除本机配对').width('100%').height(44).backgroundColor(fill).fontColor(amber).onClick(() => {
            this.getUIContext().showAlertDialog({
              title: '解除配对？', message: '将删除这台手机的配对记录和未发送草稿。',
              primaryButton: { value: '取消', action: () => {} },
              secondaryButton: { value: '解除', action: () => { this.disconnect() } }
            })
          })
          if (this.authError || this.feedback) { Text(this.authError || this.feedback).fontColor(amber) }
          Text('T3 Pocket 0.1.7').fontSize(12).fontColor(grey)
        }.width('100%').alignItems(HorizontalAlign.Start).padding(16).constraintSize({ maxWidth: 560 })
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(paper)
  }

  @Builder
  projectMenu(isNew: boolean) {
    Menu() {
      if (!isNew) {
        MenuItem({ content: '全部项目' }).selected(!this.filterId).onClick(() => { this.filterId = '' })
      }
      ForEach(this.projects, (p: Project) => {
        MenuItem({ content: p.title }).selected((isNew ? this.newProjectId : this.filterId) === p.id)
          .onClick(() => {
            if (isNew) {
              this.newProjectId = p.id
              this.selectedModel = 0
              this.feedback = ''
            } else {
              this.filterId = p.id
            }
          })
      }, (p: Project) => p.id + p.title)
    }
  }

  @Builder
  tab(text: string, scope: number) {
    Button(text, { type: ButtonType.Normal }).height(36).borderRadius(9).fontSize(13)
      .fontColor(this.listScope === scope ? accent : grey)
      .backgroundColor(this.listScope === scope ? selected : Color.Transparent)
      .onClick(() => { this.listScope = scope })
  }

  @Builder
  statusDot(t: Thread) {
    Row().width(8).height(8).borderRadius(4)
      .backgroundColor(rank(t) === 0 || t.status === 'failed' ? amber : rank(t) === 1 ? green : grey)
      .opacity(rank(t) < 2 || t.status === 'failed' ? 1 : 0.36)
      .accessibilityText(label(t))
  }

  @Builder
  item(t: Thread) {
    Row({ space: 10 }) {
      this.statusDot(t)
      Column({ space: 4 }) {
        Text(t.title).fontSize(15).fontWeight(t.id === this.current ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        Text(this.filterId ? label(t,this.connectionPhase()) + (t.latestVisibleMessage?.text ? ' · ' + t.latestVisibleMessage.text : '') :
          this.projectName(t.projectId) + ' · ' + label(t,this.connectionPhase()))
          .fontSize(12).fontColor(grey).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Text(timeLabel(t.updatedAt)).fontSize(11).fontColor(grey)
    }.width('100%').constraintSize({ minHeight: 57 }).padding({ left: 10, right: 9, top: 6, bottom: 6 })
      .backgroundColor(t.id === this.current ? selected : Color.Transparent).borderRadius(10)
      .enabled(!this.pending).onClick(() => this.open(t.id))
  }

  @Builder
  section(title: string) {
    Text(title).width('100%').height(34).padding({ left: 10 }).fontSize(12).fontWeight(FontWeight.Medium)
      .fontColor(grey).textAlign(TextAlign.Start)
  }

  @Builder
  sidebar() {
    Column({ space: 5 }) {
      Row({ space: 2 }) {
        Column({ space: 3 }) {
          Text('会话').fontSize(25).fontWeight(FontWeight.Bold).fontColor(ink)
          Row({ space: 6 }) {
            Row().width(6).height(6).borderRadius(3).backgroundColor(this.offline ? amber : green)
            Text('Mac Studio').fontSize(12).fontColor(grey)
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.current && !this.wide) { this.icon('›', '收起侧栏', () => this.toggleSidebar(), !this.pending) }
        this.icon('⚙', '设置', () => { this.screen = 'settings'; this.feedback = ''; this.epoch++; clearTimeout(this.timer); this.closeStreams() }, !this.pending)
        this.icon('＋', '新建会话或添加项目', () => this.startNew(), !this.pending)
      }.width('100%').padding({ left: 6, right: 0, top: 8, bottom: 6 })
      Row({space:5}) {
        Button('工作流').height(38).layoutWeight(1).fontColor(accent).backgroundColor(fill)
          .enabled(!this.pending).onClick(() => this.enterWorkflows())
        if (this.filterId || this.thread()?.projectId || this.projects.length === 1) {
          Button('项目资料').height(38).layoutWeight(1).fontColor(accent).backgroundColor(fill)
            .enabled(!this.pending && !this.offline)
            .onClick(() => this.openWorkspace(this.filterId || this.thread()?.projectId || this.projects[0]?.id || ''))
        }
      }.width('100%')
      Button('归档').height(34).fontSize(13).fontColor(accent).backgroundColor(Color.Transparent)
        .enabled(!this.pending && !this.offline).onClick(() => this.openArchive())
      TextInput({ placeholder: '搜索会话', text: this.search }).height(42).fontSize(14).fontColor(ink)
        .placeholderColor(grey).backgroundColor(fill).borderRadius(12).cancelButton({ style: CancelButtonStyle.INPUT })
        .onChange((value: string) => { this.search = value })
      Row({ space: 3 }) {
        Button((this.filterId ? this.projectName(this.filterId) : '全部项目') + ' ▾', { type: ButtonType.Normal })
          .height(36).constraintSize({ maxWidth: 116 }).borderRadius(9).fontSize(13)
          .fontColor(ink).backgroundColor(fill).enabled(!!this.projects.length).bindMenu(this.projectMenu(false))
        Blank()
        this.tab('全部', 0)
        this.tab('待处理', 1)
        this.tab('运行中', 2)
      }.width('100%').padding({ top: 6, bottom: 4 })
      if (this.rows().length) {
        List() {
          if (!this.search.trim() && this.listScope === 0 && this.rows().some((t: Thread) => rank(t) === 0)) {
            ListItem() { this.section('待处理') }
          }
          ForEach(this.rows().filter((t: Thread) => rank(t) === 0), (t: Thread) => {
            ListItem() { this.item(t) }
          }, (t: Thread) => t.id + t.updatedAt + label(t))
          if (!this.search.trim() && this.listScope === 0 && this.rows().some((t: Thread) => rank(t) === 1)) {
            ListItem() { this.section('运行中') }
          }
          ForEach(this.rows().filter((t: Thread) => rank(t) === 1), (t: Thread) => {
            ListItem() { this.item(t) }
          }, (t: Thread) => t.id + t.updatedAt + label(t))
          if (!this.search.trim() && this.listScope === 0 && this.rows().some((t: Thread) => rank(t) === 2)) {
            ListItem() {
              Button(this.settledExpanded ? '⌄  最近会话' : '›  最近会话', { type: ButtonType.Normal })
                .width('100%').height(36).fontSize(12).fontWeight(FontWeight.Medium).fontColor(grey)
                .backgroundColor(Color.Transparent).align(Alignment.Start).padding({ left: 10 })
                .onClick(() => { this.settledExpanded = !this.settledExpanded })
            }
          }
          if (this.settledExpanded || !!this.search.trim()) {
            ForEach(this.rows().filter((t: Thread) => rank(t) === 2), (t: Thread) => {
              ListItem() { this.item(t) }
            }, (t: Thread) => t.id + t.updatedAt + label(t))
          }
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      } else {
        Column({ space: 10 }) {
          Text(this.refreshing && !this.projects.length ? '正在同步会话…' :
            (this.search || this.listScope ? '没有匹配的会话' : '还没有会话'))
            .fontSize(15).fontColor(grey).textAlign(TextAlign.Center)
          if (!this.search && !this.listScope && this.projects.length && !this.offline) {
            Button('新建会话').height(40).backgroundColor(selected).fontColor(accent).onClick(() => this.startNew())
          }
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      }
    }.padding({ left: 13, right: 13, bottom: 4 }).height('100%').backgroundColor(paper)
      .width(this.wide ? this.paneWidth() : '100%')
  }

  @Builder
  newModelMenu() {
    Menu() {
      ForEach(this.models(), (m: Model, index: number) => {
        MenuItem({ content: m.model + ' · ' + m.instanceId }).selected(this.selectedModel === index)
          .onClick(() => { this.selectedModel = index })
      }, (m: Model) => m.instanceId + ':' + m.model)
    }
  }

  @Builder
  folderPicker() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('Mac Studio · cpolar').fontSize(14).fontWeight(FontWeight.Medium).fontColor(ink).layoutWeight(1)
        Button('主目录').height(36).fontSize(12).backgroundColor(fill).fontColor(accent)
          .enabled(!this.pending).onClick(() => this.browse('~/'))
        Button('上一级').height(36).fontSize(12).backgroundColor(fill).fontColor(accent)
          .enabled(!!this.folderPath && this.folderPath !== '/' && !this.pending).onClick(() => this.backFolder())
      }.width('100%')
      if (this.folderLoading) {
        Text('正在读取 Studio 目录…').fontSize(14).fontColor(grey).width('100%')
      } else if (this.folderError) {
        Text(this.folderError).fontSize(14).fontColor(amber).width('100%')
        Button('扫码开启目录浏览').height(44).width('100%').backgroundColor(accent).fontColor(onAccent)
          .onClick(() => this.beginPairUpdate())
        Button('在 T3 Code 网页中选择目录 ↗').height(44).width('100%').backgroundColor(fill).fontColor(accent)
          .onClick(() => this.openOfficial())
      } else if (this.folderPath) {
        Text(this.folderPath).fontSize(12).fontColor(grey).width('100%').maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.makeFolder) {
          Row({ space: 6 }) {
            Button(this.folderAlreadyAdded() ? '已是 Studio 项目' : '添加此文件夹')
              .height(43).layoutWeight(1).fontSize(13).backgroundColor(accent).fontColor(onAccent)
              .enabled(this.folderPath !== '/' && !this.pending && !this.folderAlreadyAdded() && !this.offline)
              .onClick(() => this.createProject())
            Button('新建文件夹').height(43).layoutWeight(1).fontSize(13).backgroundColor(fill).fontColor(accent)
              .enabled(!this.pending).onClick(() => { this.makeFolder = true })
          }.width('100%')
          if (!this.folderEntries.length) { Text('没有子文件夹').fontSize(13).fontColor(grey).width('100%') }
          ForEach(this.folderEntries, (folder: Folder) => {
            this.settingLink(folder.name, '文件夹', () => { if (!this.pending) this.browse(folder.fullPath) })
          }, (folder: Folder) => folder.fullPath)
        } else {
          TextInput({ placeholder: '新文件夹名称', text: this.folderName }).height(46).maxLength(120)
            .backgroundColor(fill).fontColor(ink).placeholderColor(grey).enableKeyboardOnFocus(true).enabled(!this.pending)
            .onChange((value: string) => { this.folderName = value })
          Button(this.pending ? '添加中…' : '新建并添加项目').height(44).width('100%')
            .backgroundColor(accent).fontColor(onAccent).enabled(!!this.folderName.trim() && !this.pending && !this.offline)
            .onClick(() => this.createProject())
          Button('取消新建文件夹').height(42).width('100%').fontColor(accent).backgroundColor(fill).enabled(!this.pending)
            .onClick(() => { this.makeFolder = false; this.folderName = ''; this.feedback = '' })
        }
      }
    }.width('100%')
  }

  @Builder
  newView() {
    Column() {
      Row({ space: 6 }) {
        this.icon('‹', '取消新建', () => this.closeNew(), !this.pending)
        Text('新建').fontSize(21).fontWeight(FontWeight.Bold).fontColor(ink)
      }.width('100%').padding({ left: 8, right: 12, top: 6, bottom: 6 })
      Divider().color(line)
      Scroll() {
        Column({ space: 16 }) {
          Row({ space: 6 }) {
            Button('新建会话', { type: ButtonType.Normal }).height(42).layoutWeight(1).borderRadius(10)
              .fontColor(this.addMode === 'thread' ? accent : ink)
              .backgroundColor(this.addMode === 'thread' ? selected : fill).enabled(!this.pending)
              .onClick(() => { this.addMode = 'thread'; this.feedback = '' })
            Button('添加项目', { type: ButtonType.Normal }).height(42).layoutWeight(1).borderRadius(10)
              .fontColor(this.addMode === 'project' ? accent : ink)
              .backgroundColor(this.addMode === 'project' ? selected : fill).enabled(!this.pending)
              .onClick(() => {
                this.addMode = 'project'
                this.feedback = ''
                if (!this.folderPath || this.folderError) this.browse(this.folderPath || '~/')
              })
          }.width('100%')
          if (this.addMode === 'project') {
            this.folderPicker()
          } else {
            Text('项目').fontSize(13).fontColor(grey).width('100%')
            if (this.projects.length) {
              Button((this.newProjectId ? this.projectName(this.newProjectId) : '选择项目') + ' ▾')
                .height(46).width('100%').backgroundColor(fill).fontColor(ink).enabled(!this.pending)
                .bindMenu(this.projectMenu(true))
            } else {
              Text('先添加项目，再创建会话。').fontSize(14).fontColor(grey)
            }
            TextInput({ placeholder: '会话标题（可选）', text: this.title }).height(46).maxLength(120)
              .backgroundColor(fill).fontColor(ink).placeholderColor(grey).enabled(!this.pending)
              .onChange((value: string) => { this.title = value })
            if (this.newProjectId) {
              Text('模型').fontSize(13).fontColor(grey).width('100%')
              Button((this.models()[this.selectedModel]?.model || '选择模型') + ' ▾')
                .height(45).width('100%').backgroundColor(fill).fontColor(ink).enabled(!this.pending)
                .bindMenu(this.newModelMenu())
            }
            Button(this.pending ? '创建中…' : '创建会话').height(46).width('100%')
              .backgroundColor(accent).fontColor(onAccent)
              .enabled(!this.pending && !this.offline && !!this.newProjectId).onClick(() => this.addChat())
          }
        }.padding(20).width('100%').constraintSize({ maxWidth: 520 })
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.layoutWeight(1).width('100%').backgroundColor(paper)
  }

  @Builder
  workflowView() {
    Column() {
      Row({ space: 8 }) {
        this.icon('‹', '返回', () => {
          if (this.workflowId) this.selectWorkflow('')
          else this.leaveWorkflows()
        }, !this.workflowSaving)
        Text(this.workflowId ? '运行详情' : '工作流').fontSize(22).fontWeight(FontWeight.Bold)
          .fontColor(ink).layoutWeight(1)
        Button('刷新').height(36).fontColor(accent).backgroundColor(fill)
          .enabled(!this.workflowSaving).onClick(() => {
            this.watchWorkflows()
            if (this.workflowId) this.readWorkflow()
          })
      }.width('100%').padding({ left:8, right:14, top:6, bottom:6 })
      Divider().color(line)
      Scroll() {
        Column({ space: 10 }) {
          if (this.workflowError) {
            Text(this.workflowError).fontSize(14).fontColor(amber).width('100%')
          }
          if (this.workflowId) {
            if (this.workflowRun) this.workflowRunView()
            else if (!this.workflowError) Text('正在读取运行…').fontColor(grey)
          } else if (this.workflowList) {
            TextInput({placeholder:'搜索工作流运行',text:this.workflowSearch})
              .height(44).backgroundColor(fill).onChange((value: string) => { this.workflowSearch = value })
            if (!this.workflowRows().length) Text(this.workflowSearch ? '没有匹配的运行' : 'Studio 暂无工作流运行')
              .fontColor(grey).width('100%')
            ForEach(this.workflowRows(), (run: WorkflowRun) => {
              this.settingLink(run.title || run.workflow, workflowLabel(run.status) + (run.retired ? ' · 版本停用' : '') +
                (run.detail ? ' · ' + run.detail : ''), () => this.selectWorkflow(run.runId))
            }, (run: WorkflowRun) => JSON.stringify(run))
            ForEach(this.workflowList.questions.filter((question: WorkflowQuestion) =>
              !this.workflowList?.runs.some((run: WorkflowRun) => run.runId === question.runId)), (question: WorkflowQuestion) => {
              this.settingLink(question.request?.title || question.name,'待回答',() => this.selectWorkflow(question.runId))
            }, (question: WorkflowQuestion) => JSON.stringify([question.runId,question.name,question.askedAt]))
            ForEach(this.workflowList.workflows,(definition: WorkflowSummary) => {
              Text(definition.name + ' v' + definition.version +
                (definition.triggers.length ? ' · ' + definition.triggers.join('、') : '')).fontColor(grey).fontSize(13).width('100%')
            },(definition: WorkflowSummary) => JSON.stringify(definition))
          } else if (!this.workflowError) Text('正在连接 Studio 工作流…').fontColor(grey)
        }.width('100%').constraintSize({maxWidth:760}).padding(16).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(paper)
  }

  @Builder
  workflowRunView() {
    Column({ space: 11 }) {
      Text(this.workflowRun!.run.title || this.workflowRun!.run.workflow).fontSize(23).fontWeight(FontWeight.Bold).fontColor(ink)
      Text(workflowLabel(this.workflowRun!.run.status) + (this.workflowRun!.run.retired ? ' · 版本停用' : '')).fontSize(14).fontColor(accent)
      if (this.workflowRun!.run.detail) Text(this.workflowRun!.run.detail).fontSize(14).fontColor(grey)
      if (this.workflowResult(this.workflowRun!.run.result)) {
        Text(this.workflowResult(this.workflowRun!.run.result)).fontSize(14).fontColor(ink).copyOption(CopyOptions.LocalDevice)
      }
      if (this.workflowRun!.run.resumesAt) Text('计划恢复 · ' + timeLabel(this.workflowRun!.run.resumesAt)).fontSize(13).fontColor(grey)
      if (this.workflowUnconfirmed === this.workflowRun!.run.runId) Text('操作结果待核对').fontSize(14).fontColor(amber)
      if (this.workflowRun!.run.parentRunId) {
        Button('查看上级运行').height(38).fontColor(accent).backgroundColor(fill)
          .enabled(!this.workflowSaving).onClick(() => this.selectWorkflow(this.workflowRun!.run.parentRunId || ''))
      }
      Row({ space: 8 }) {
        if (this.workflowRun!.run.status === 'paused' && !this.workflowRun!.run.retired) {
          Button('恢复运行').height(40).fontColor(accent).backgroundColor(fill)
            .enabled(!this.workflowSaving && this.workflowUnconfirmed !== this.workflowRun!.run.runId)
            .onClick(() => this.confirmWorkflow('workflows.resume','恢复此运行'))
        }
        if (['running','waiting','paused'].includes(this.workflowRun!.run.status)) {
          Button('取消运行').height(40).fontColor(amber).backgroundColor(fill)
            .enabled(!this.workflowSaving && this.workflowUnconfirmed !== this.workflowRun!.run.runId)
            .onClick(() => this.confirmWorkflow('workflows.cancel','取消此运行'))
        }
      }
      ForEach(this.workflowQuestions(),(question: WorkflowQuestion) => {
        Column({ space:8 }) {
          Text(question.request?.title || question.name).fontWeight(FontWeight.Bold).fontColor(ink)
          if (question.request?.data?.body) Text(question.request.data.body).fontColor(ink).copyOption(CopyOptions.LocalDevice)
          if (workflowChoices(question).length) {
            TextInput({placeholder:'答复理由',text:this.workflowReason}).onChange((text: string) => { this.workflowReason = text })
          }
          ForEach(workflowChoices(question),(choice: WorkflowChoice) => {
            Button(choice.value).height(40)
              .enabled(!this.workflowSaving && this.workflowUnconfirmed !== this.workflowRun!.run.runId &&
                (!choice.requireReason || !!this.workflowReason.trim()))
              .onClick(() => this.confirmWorkflow('workflows.answer',choice.value,question,choice))
            if (choice.description) Text(choice.description).fontSize(13).fontColor(grey)
          },(choice: WorkflowChoice) => choice.value)
        }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(fill).borderRadius(12).padding(12)
      },(question: WorkflowQuestion) => JSON.stringify([question.runId,question.name,question.askedAt]))
      ForEach(this.workflowRun!.steps,(step: WorkflowStep) => {
        Column({ space:4 }) {
          Text(step.name).fontWeight(FontWeight.Medium).fontColor(ink)
          Text(workflowLabel(step.kind) + ' · ' + workflowLabel(step.status) + ' · 尝试 ' + step.attempts +
            (step.ahead === undefined ? '' : ' · 前面 ' + step.ahead)).fontColor(grey).fontSize(13)
          if (step.detail) Text(step.detail).fontColor(grey).fontSize(13)
          if (step.said) Text(step.said).fontColor(ink).copyOption(CopyOptions.LocalDevice)
          if (this.workflowResult(step.result)) {
            Text(this.workflowResult(step.result)).fontColor(ink).copyOption(CopyOptions.LocalDevice)
          }
          if (step.threadId && !step.environmentId && this.threads.some((thread: Thread) => thread.id === step.threadId && !thread.archivedAt)) {
            Button('查看会话').height(36).fontColor(accent).backgroundColor(selected).enabled(!this.workflowSaving)
              .onClick(() => { this.leaveWorkflows(); this.open(step.threadId || '') })
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(fill).borderRadius(10)
      },(step: WorkflowStep) => JSON.stringify(step))
      ForEach(this.workflowRun!.children ?? [],(child: WorkflowRun) => {
        this.settingLink(child.title || child.workflow,workflowLabel(child.status),() => this.selectWorkflow(child.runId))
      },(child: WorkflowRun) => JSON.stringify(child))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  copyCode(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,text)
      pasteboard.getSystemPasteboard().setData(data).then(() => { this.feedback = '已复制代码' })
        .catch(() => { this.feedback = '无法写入剪贴板' })
    } catch (e) { this.feedback = '无法写入剪贴板' }
  }
  confirmLink(address: string): void {
    if (!markdownLink(address)) return
    this.getUIContext().showAlertDialog({
      title:'打开链接', message:address,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'打开浏览器',action:() => {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext
        context.openLink(address).catch(() => { this.feedback = '无法打开链接' })
      }}
    })
  }

  @Builder
  markdownBlock(block: MarkdownBlock) {
    if (block.kind === 'rule') {
      Divider().color(line)
    } else if (block.kind === 'code') {
      Column({ space:4 }) {
        Row() {
          Text(block.language || '代码').fontSize(12).fontColor(grey).layoutWeight(1)
          Button('复制').height(34).fontSize(12).fontColor(accent).backgroundColor(fill)
            .onClick(() => this.copyCode(block.text))
        }.width('100%')
        Scroll() {
          Text(block.text || ' ').fontFamily('monospace').fontSize(13).fontColor(ink)
            .copyOption(CopyOptions.LocalDevice)
        }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
      }.width('100%').padding(9).backgroundColor(fill).borderRadius(9)
    } else if (block.kind === 'table') {
      Scroll() {
        Row({ space:4 }) {
          ForEach(block.cells ?? [], (cell: string) => {
            Text(cell).width(126).fontColor(ink).fontSize(13).padding(5)
              .fontWeight(block.level ? FontWeight.Bold : FontWeight.Normal).copyOption(CopyOptions.LocalDevice)
          })
        }
      }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
        .backgroundColor(block.level ? selected : fill)
    } else {
      Text() {
        ForEach(markdownInline(block.text), (span: MarkdownSpan) => {
          if (span.kind === 'link' && span.url) {
            Span(span.text).fontColor(accent).decoration({ type:TextDecorationType.Underline })
              .onClick(() => this.confirmLink(span.url || ''))
          } else if (span.kind === 'strike') {
            Span(span.text).decoration({type:TextDecorationType.LineThrough})
          } else {
            Span(span.text)
              .fontStyle(span.kind === 'emphasis' ? FontStyle.Italic : FontStyle.Normal)
              .fontWeight(span.kind === 'strong' || block.kind === 'heading' ? FontWeight.Bold : FontWeight.Normal)
              .fontFamily(span.kind === 'code' ? 'monospace' : 'sans-serif')
          }
        })
      }.fontColor(block.kind === 'quote' ? grey : ink)
        .fontSize(block.kind === 'heading' ? 24 - block.level : 16)
        .padding({left:block.kind === 'list' ? 12 * block.level : block.kind === 'quote' ? 12 : 0})
        .lineHeight(24).copyOption(CopyOptions.LocalDevice)
    }
  }

  openSecret(item?: TimelineEntry): void {
    if (!this.current || !this.environment || this.pending || this.heldSend || this.offline) return
    if (item && (!item.ownMessage || !item.itemId || item.state !== 'pending')) return
    const fields: SecretField[] = [{name:'',label:'秘密值'}]
    this.secretFields = item?.secretFields ?? fields
    this.secretItem = item
    this.secretError = ''
    this.secretName = ''
    this.secretValues = []
    this.epoch++
    this.refreshing = false
    clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'secret'
  }
  closeSecret(): void {
    this.secretItem = undefined
    this.secretName = ''
    this.secretValues = []
    this.secretError = ''
    this.screen = 'desk'
    if (this.active) this.sync()
  }
  changeSecret(id: string,value: string): void {
    this.secretValues = [...this.secretValues.filter((draft: AnswerDraft) => draft.id !== id),{id:id,values:[value]}]
  }
  secretValue(id: string): string {
    return this.secretValues.find((draft: AnswerDraft) => draft.id === id)?.values[0]?.trim() || ''
  }
  readySecret(): boolean {
    return !this.pending && (this.secretItem !== undefined || /^[A-Za-z_][A-Za-z0-9_]{0,63}$/.test(this.secretName.trim())) &&
      this.secretFields.every((field: SecretField) => field.optional === true || !!this.secretValue(field.name)) &&
      this.secretFields.some((field: SecretField) => !!this.secretValue(field.name))
  }
  async submitSecret(decline: boolean = false): Promise<void> {
    if (this.pending || (!decline && !this.readySecret()) || !this.active || this.screen !== 'secret') return
    const session = this.session
    const thread = this.current
    const item = this.secretItem
    const label = this.secretName.trim()
    let value = this.secretValue('')
    const values: Record<string,string> = {}
    if (item?.secretFields && !decline) {
      for (const field of this.secretFields) {
        if (['__proto__','constructor','prototype'].includes(field.name)) return
        const typed = this.secretValue(field.name)
        if (typed) values[field.name] = typed
      }
    }
    this.secretValues = []
    this.pending = true
    this.secretError = ''
    try {
      await describe(session)
      const shell = await fetchShell(session)
      const fresh = shell.threads.find((row: Thread) => row.id === thread && !row.archivedAt && !row.deletedAt)
      if (!fresh || !acceptSnapshot(this.shellVersion,shell)) throw new Error('会话已改变')
      const detail = item && item.itemId ? await fetchFeed(session,thread,false) : undefined
      if (session !== this.session || this.current !== thread || !this.active || this.screen !== 'secret') return
      if (item && item.itemId) {
        const current = detail?.lines.find((row: TimelineEntry) => row.itemId === item.itemId && row.ownMessage &&
          row.type === 'secret_request' && row.state === 'pending')
        if (!current || JSON.stringify(current.secretFields) !== JSON.stringify(item.secretFields) ||
            current.secretDelivery !== item.secretDelivery) throw new Error('请求已改变')
        const reply: SecretAnswer = {type:decline ? 'decline' : 'save'}
        if (!decline) {
          if (item.secretFields) reply.values = values
          else reply.secret = value
        }
        const payload: SecretResponse = {threadId:thread,turnItemId:item.itemId,answer:reply}
        await answerSecret(session,payload)
        this.closeSecret()
        this.feedback = 'Studio 已确认安全请求答复'
      } else if (!decline) {
        const file = await storePastedSecret(session,thread,value)
        if (session !== this.session || this.current !== thread || !this.active || this.screen !== 'secret') return
        const reference = secretReference(label,file)
        this.closeSecret()
        this.pending = false
        this.insert(reference)
        this.feedback = '已把 Studio 的秘密引用加入草稿'
      }
    } catch (e) {
      if (this.screen === 'secret') this.secretError = 'Studio 未确认操作。请先核对请求状态。'
    } finally {
      value = ''
      this.pending = false
    }
  }

  @Builder
  secretView() {
    Column() {
      Row({space:8}) {
        this.icon('‹','关闭安全输入',() => this.closeSecret(),!this.pending)
        Text(this.secretItem ? '答复安全请求' : '安全附加秘密').fontSize(22).fontWeight(FontWeight.Bold).fontColor(ink)
      }.width('100%').padding(8)
      Divider().color(line)
      Scroll() {
        Column({space:10}) {
          if (this.secretItem) {
            Text(this.secretItem.text).fontSize(15).fontColor(ink)
          } else {
            TextInput({placeholder:'引用名称，如 API_KEY', text:this.secretName}).maxLength(64)
              .enableAutoFill(false).enabled(!this.pending).onChange((value: string) => { this.secretName = value })
          }
          Text(!this.secretItem || this.secretItem.secretDelivery === 'file' ?
            'Studio 会保存到专用文件，在工作期间允许代理命令读取。请仅提交你愿意提供的值。' :
            '值会通过 Studio 的安全输入通道提交。').fontSize(13).fontColor(grey)
          ForEach(this.secretFields,(field: SecretField) => {
            Text(field.label + (field.optional ? '（可选）' : '')).fontSize(14).fontColor(ink)
            TextInput({placeholder:field.placeholder || field.label,text:this.secretValue(field.name)})
              .type(InputType.Password).showPasswordIcon(false).enableAutoFill(false)
              .copyOption(CopyOptions.None).maxLength(4096).enabled(!this.pending)
              .onChange((value: string) => { this.changeSecret(field.name,value) })
          },(field: SecretField) => field.name)
          Button(this.secretItem ? '确认提交' : '保存并加入引用').height(44).width('100%')
            .enabled(this.readySecret()).onClick(() => this.submitSecret())
          if (this.secretItem) {
            Button('拒绝请求').height(40).width('100%').enabled(!this.pending).onClick(() => {
              this.getUIContext().showAlertDialog({title:'拒绝安全请求？',message:'Studio 会结束这项请求。',
                primaryButton:{value:'返回',action:() => {}},
                secondaryButton:{value:'拒绝',action:() => { this.submitSecret(true) }}})
            })
          }
          if (this.secretError) Text(this.secretError).fontSize(14).fontColor(amber)
        }.width('100%').constraintSize({maxWidth:560}).padding(16).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(paper)
  }

  confirmDecline(item: TimelineEntry): void {
    if (this.pending || this.offline || item.state !== 'pending' || !item.itemId || !item.ownMessage) return
    this.getUIContext().showAlertDialog({title:'拒绝请求',message:item.heading,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'拒绝',action:() => { this.declineRequest(item) }}})
  }
  async declineRequest(item: TimelineEntry): Promise<void> {
    const id = this.current
    const session = this.session
    if (this.pending || !this.active || !item.itemId || item.originThread !== id ||
        this.actionUnconfirmed === item.itemId) return
    this.pending = true
    let sent = false
    try {
      await describe(session)
      const data = await fetchFeed(session,id,false)
      const fresh = data.lines.some((row: TimelineEntry) => row.ownMessage && row.type === item.type &&
        row.itemId === item.itemId && row.state === 'pending')
      if (!fresh || this.session !== session || this.current !== id || !this.active) throw new Error('请求已改变')
      const payload: RequestReply = {threadId:id,turnItemId:item.itemId}
      let method = ''
      if (item.type === 'link_request') {
        method = 'peerLinks.answerRequest'
        const reply: DeclineReply = {type:'decline'}
        payload.answer = reply
      } else if (item.type === 'handoff_request') {
        method = 'threadHandoff.cancel'
      } else if (item.type === 'feedback_request') {
        method = 'agentFeedback.answerRequest'
        payload.answer = 'decline'
        payload.includeConversation = false
      } else return
      sent = true
      await workflowOperation(session,method,payload)
      this.actionUnconfirmed = item.itemId
      this.feedback = 'Studio 已确认拒绝'
    } catch (e) {
      if (sent && !(e instanceof CommandRejected)) this.actionUnconfirmed = item.itemId
      this.feedback = 'Studio 未确认该操作，请刷新请求状态'
    } finally { this.pending = false; this.sync() }
  }

  @Builder
  runtimeCard(row: TimelineEntry) {
    if (this.pendingRuntime(row) && row.type === 'approval_request') {
      Column({ space:6 }) {
        ForEach(this.approvalChoices(row),(option: ApprovalOption) => {
          if (option.warning) Text(option.warning).fontSize(13).fontColor(amber)
          Button(option.label).height(40).fontColor(accent).backgroundColor(selected)
            .enabled(this.canAnswer(row)).onClick(() =>
              this.confirmRuntime(row,option.label + ' · ' + (option.warning || row.heading),option.decision))
        },(option: ApprovalOption) => option.decision)
      }.alignItems(HorizontalAlign.Start)
    } else if (this.pendingRuntime(row) && row.type === 'user_input_request') {
      Column({ space:8 }) {
        ForEach(row.questions ?? [],(question: InputQuestion) => {
          Text(question.header || question.question).fontWeight(FontWeight.Bold).fontColor(ink)
          ForEach(question.options ?? [],(option: InputOption) => {
            Button((this.answerValues(question.id).includes(option.value ?? option.label) ? '✓ ' : '') + option.label)
              .height(38).fontColor(accent).backgroundColor(fill).enabled(!this.pending)
              .onClick(() => this.changeAnswer(question,option.value ?? option.label,true))
            if (option.description) Text(option.description).fontColor(grey).fontSize(12)
          },(option: InputOption) => option.value ?? option.label)
          if (question.allowCustomAnswer || !question.options?.length) {
            TextInput({placeholder:'输入答复'}).enabled(!this.pending)
              .onChange((value: string) => this.changeAnswer(question,value))
          }
        },(question: InputQuestion) => question.id)
        Button('提交答复').height(40).enabled(this.canAnswer(row))
          .onClick(() => this.confirmRuntime(row,'提交答复'))
      }.alignItems(HorizontalAlign.Start)
    } else if (row.type === 'secret_request' && row.state === 'pending' && row.ownMessage) {
      Button('安全输入').height(36).fontColor(accent).backgroundColor(fill)
        .enabled(!this.pending && !this.offline && !this.heldSend).onClick(() => this.openSecret(row))
    } else if (['link_request','feedback_request','handoff_request'].includes(row.type) &&
      row.state === 'pending' && row.ownMessage) {
      Row({space:8}) {
        Button(row.type === 'link_request' ? '在 Studio 完成连接' :
          row.type === 'handoff_request' ? '在 Studio 选择交接目标' : '在 Studio 预览反馈')
          .height(36).fontColor(accent).backgroundColor(fill).onClick(() => this.openOfficial())
        Button('拒绝').height(36).fontColor(amber).backgroundColor(fill)
          .enabled(!this.pending && !this.offline && this.actionUnconfirmed !== row.itemId)
          .onClick(() => this.confirmDecline(row))
      }
    }
  }

  @Builder
  bubble(m: TimelineEntry) {
    Column({ space: 5 }) {
      if (m.heading || m.state) {
        Text([m.heading,itemState(m.state)].filter(Boolean).join(' · ')).fontSize(13).fontColor(accent)
      }
      if (m.streaming) { Text('正在回复…').fontSize(12).fontColor(accent) }
      if (m.attachments?.length) {
        ForEach(m.attachments ?? [],(info: PhotoInfo) => {
          if (info.id && ['image','file'].includes(info.type)) {
            Button('保存 · ' + info.name).height(36).fontSize(13).fontColor(accent).backgroundColor(selected)
              .enabled(!this.savingAttachment && !this.offline).onClick(() => this.saveAttachment(info))
          } else Text(info.name || '未知附件').fontSize(13).fontColor(grey)
        },(info: PhotoInfo) => info.id || JSON.stringify(info))
      }
      if (m.type !== 'user_message' && m.text) {
        ForEach(markdownBlocks(m.text), (block: MarkdownBlock) => {
          this.markdownBlock(block)
        }, (block: MarkdownBlock) => JSON.stringify(block))
      } else if (m.text || m.attachments?.length) {
        Text(m.text || '〔附件〕').fontSize(16).lineHeight(25).fontColor(ink).copyOption(CopyOptions.LocalDevice)
      }
      if (m.diff) {
        Button(this.expandedDiff === m.key ? '收起差异' : '查看差异').height(38).fontColor(accent).backgroundColor(fill)
          .onClick(() => { this.expandedDiff = this.expandedDiff === m.key ? '' : m.key })
        if (this.expandedDiff === m.key) {
          Text(m.diff).fontFamily('monospace').fontSize(13).fontColor(ink).copyOption(CopyOptions.LocalDevice)
        }
      }
      if (m.targetThreadId && this.threads.some((thread: Thread) => thread.id === m.targetThreadId && !thread.archivedAt && !thread.deletedAt)) {
        Button('查看相关会话').height(38).fontColor(accent).backgroundColor(fill)
          .enabled(!this.pending).onClick(() => this.open(m.targetThreadId || ''))
      }
      this.runtimeCard(m)
    }.alignItems(HorizontalAlign.Start).constraintSize({ maxWidth: m.type === 'user_message' ? '86%' : '100%' })
      .padding(m.type === 'user_message' ? 13 : 0).borderRadius(15)
      .backgroundColor(m.type === 'user_message' ? fill : Color.Transparent)
  }

  @Builder
  composer() {
    Column({ space: 1 }) {
      if (this.photoUri) {
        Row({ space: 10 }) {
          if (this.attachmentImage) Image(this.photoUri).width(44).height(44).borderRadius(8).objectFit(ImageFit.Cover)
          Text(this.attachmentName).fontSize(13).fontColor(grey).layoutWeight(1)
          this.icon('×', '移除附件', () => {
            this.photos.delete(this.current)
            this.showAttachment(undefined)
            this.feedback = ''
          }, !this.pending)
        }.width('100%').padding({ left: 10, right: 4, top: 4 })
      }
      TextArea({ placeholder: '给 Studio 发消息…', text: this.draft }).fontSize(16).fontColor(ink).placeholderColor(grey)
        .backgroundColor(Color.Transparent).width('100%')
        .constraintSize({ minHeight: 46, maxHeight: 124 }).enableKeyboardOnFocus(true).enabled(!this.pending && !this.heldSend)
        .onChange((value: string) => this.saveDraft(value))
      Row({ space: 5 }) {
        Button('＋', { type: ButtonType.Normal }).fontSize(22).width(44).height(44).padding(0)
          .borderRadius(12).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText('添加图片或常用指令').enabled(!this.pending).bindMenu(this.actions)
        Text(this.thread()?.modelSelection?.model || 'Studio').layoutWeight(1)
          .fontColor(grey).fontSize(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.pending) {
          LoadingProgress().width(24).height(24).margin({ right: 10 }).color(accent)
        } else if (this.thread() && busy(this.thread()!)) {
          Button('排队').height(40).fontSize(13).fontColor(accent).backgroundColor(selected)
            .enabled(this.canSend() && !!this.thread()?.activeRunId).onClick(() => this.send(true))
          Button('Steer ↑').height(40).fontSize(13).fontColor(onAccent).backgroundColor(accent)
            .accessibilityText('Steer，发送给当前执行').enabled(this.canSend()).onClick(() => this.send())
        } else {
          Button('↑').width(42).height(42).padding(0).fontSize(23).fontColor(onAccent)
            .backgroundColor(accent).accessibilityText('发送').enabled(this.canSend()).onClick(() => this.send())
        }
      }.width('100%').padding({ right: 4 })
    }.width('100%').padding(5).border({ width: 1, color: line, radius: 23 }).backgroundColor(fill)
  }

  @Builder
  threadActions() {
    Menu() {
      if (this.environment?.capabilities?.threadPinning) {
        MenuItem({content:this.thread()?.pinnedAt ? '取消置顶' : '置顶'})
          .onClick(() => this.editThread(this.thread()?.pinnedAt ? 'thread.unpin' : 'thread.pin','更改置顶'))
      }
      if (this.environment?.capabilities?.threadSnooze) {
        MenuItem({content:this.thread()?.snoozedUntil ? '结束稍后提醒' : '一小时后提醒'})
          .onClick(() => this.editThread(this.thread()?.snoozedUntil ? 'thread.unsnooze' : 'thread.snooze','稍后提醒'))
      }
      MenuItem({content:'标为未读'}).onClick(() => this.editThread('thread.mark-unread','标为未读'))
      MenuItem({content:'归档会话'}).onClick(() => this.editThread('thread.archive','归档此会话？'))
      if (this.thread() && !busy(this.thread()!)) {
        if (this.threadProvider()?.showInteractionModeToggle) {
          MenuItem({content:this.thread()?.interactionMode === 'plan' ? '切换到普通模式' : '切换到计划模式'})
            .onClick(() => this.setThreadPreference('thread.interaction-mode.set',
              this.thread()?.interactionMode === 'plan' ? 'default' : 'plan'))
        }
        ForEach(this.threadProvider()?.supportedRuntimeModes ?? [],(mode: string) => {
          MenuItem({content:'权限模式 · ' + mode}).selected(mode === this.thread()?.runtimeMode)
            .onClick(() => this.setThreadPreference('thread.runtime-mode.set',mode))
        },(mode: string) => mode)
        ForEach(this.knownModels(),(model: Model) => {
          MenuItem({content:'模型 · ' + model.model + ' · ' + model.instanceId})
            .onClick(() => this.setThreadPreference('thread.model-selection.set','',model))
        },(model: Model) => model.instanceId + ':' + model.model)
      }
    }
  }

  @Builder
  archiveView() {
    Column() {
      Row({space:8}) {
        this.icon('‹','返回',() => this.backArchive(),!this.pending)
        Text(this.archiveId ? '归档会话' : '归档').fontSize(22).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
        if (this.archiveId) {
          Button('恢复会话').height(40).enabled(!this.archiveBusy && !this.pending).onClick(() => this.unarchive())
        } else {
          Button('刷新').height(38).enabled(!this.archiveBusy).onClick(() => this.readArchive())
        }
      }.width('100%').padding(8)
      if (this.archiveError) Text(this.archiveError).fontSize(14).fontColor(amber).padding(10)
      if (this.archiveBusy) LoadingProgress().width(24).height(24).color(accent)
      List({space:8}) {
        if (this.archiveId) {
          ForEach(this.archiveLines,(row: TimelineEntry) => {
            ListItem() {
              Column({space:4}) {
                if (row.heading) Text(row.heading).fontSize(13).fontColor(accent)
                Text(row.text || itemState(row.state)).fontSize(15).fontColor(ink).copyOption(CopyOptions.LocalDevice)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          },(row: TimelineEntry) => row.key)
        } else {
          ForEach(this.archived,(thread: Thread) => {
            ListItem() {
              this.settingLink(thread.title,'归档 · ' + timeLabel(thread.archivedAt || thread.updatedAt),
                () => { if (!this.archiveBusy) this.readArchive(thread.id) })
            }
          },(thread: Thread) => thread.id)
          if (!this.archiveBusy && !this.archiveError && !this.archived.length) {
            ListItem() { Text('没有归档会话').fontColor(grey).fontSize(14) }
          }
        }
      }.width('100%').layoutWeight(1).padding(14)
    }.width('100%').height('100%').backgroundColor(paper)
  }

  @Builder
  queueView() {
    Column({ space:6 }) {
      Button((this.queueExpanded ? '收起队列' : '查看队列') + ' · ' + this.queued.length)
        .height(35).fontSize(13).fontColor(accent).backgroundColor(fill)
        .onClick(() => { this.queueExpanded = !this.queueExpanded })
      if (this.queueExpanded) {
        Scroll() {
          Column({ space:8 }) {
            ForEach(this.queued,(row: QueuedRun) => {
              Column({ space:4 }) {
                Text((row.held ? '已暂停' : '排队中') + (row.text ? ' · ' + row.text : ''))
                  .fontSize(13).fontColor(ink).maxLines(4).textOverflow({overflow:TextOverflow.Ellipsis})
                if (row.id === this.editQueuedId) {
                  TextArea({text:this.editQueuedText,placeholder:'编辑排队消息'}).height(64)
                    .onChange((text: string) => { this.editQueuedText = text })
                  Button('保存修改').height(32).enabled(!this.pending && !this.offline)
                    .onClick(() => this.queueControl(row,'queued-run.edit','保存队列中的修改'))
                }
                Row({space:4}) {
                  Button('编辑').height(32).fontSize(12).enabled(!this.pending && !this.offline && row.text !== undefined)
                    .onClick(() => this.editQueue(row))
                  Button('开始').height(32).fontSize(12).enabled(!this.pending && !this.offline && this.actionUnconfirmed !== row.id)
                    .onClick(() => this.queueControl(row,'queued-run.start','开始此排队运行'))
                  Button('取消').height(32).fontSize(12).enabled(!this.pending && !this.offline && this.actionUnconfirmed !== row.id)
                    .onClick(() => this.queueControl(row,'queued-run.cancel','取消此排队运行'))
                }
              }.width('100%').alignItems(HorizontalAlign.Start).padding(8).backgroundColor(fill)
            },(row: QueuedRun) => JSON.stringify(row))
          }.width('100%')
        }.width('100%').constraintSize({maxHeight:150})
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({left:12,right:12})
  }

  @Builder
  detail() {
    Column() {
      Row({ space: 3 }) {
        this.icon('☰', this.sidebarVisible() ? '收起侧栏' : '展开侧栏',
          () => this.toggleSidebar(), !this.pending)
        Column({ space: 3 }) {
          Text(this.thread()?.title || '正在打开…').fontSize(17).fontWeight(FontWeight.Bold).fontColor(ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(this.projectName(this.thread()?.projectId || '') +
            (this.thread() ? ' · ' + label(this.thread()!,this.connectionPhase()) : ''))
            .fontSize(12).fontColor(grey).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding({ left: this.wide ? 12 : 2 })
        Button('⋯').width(39).height(40).fontSize(23).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText('会话操作').enabled(!this.pending && !this.offline && this.loaded).bindMenu(this.threadActions())
        this.icon('↗', '打开 T3 Code 网页工作台', () => this.openOfficial())
        if (this.thread()?.activeRunId && this.environment?.capabilities?.threadStop) {
          this.icon('■', '请求停止当前运行', () => this.confirmStop(),
            !this.pending && !this.offline && !this.thread()?.latestRunStopRequested)
        }
      }.width('100%').padding({ left: 6, right: 7, top: 5, bottom: 5 })
      Divider().color(line)
      if (this.thread()?.pendingRuntimeRequest) {
        Row({ space: 8 }) {
          Text('Studio · ' + label(this.thread()!)).fontColor(amber).fontSize(13).layoutWeight(1)
          Button('打开工作台 ↗').height(36).fontSize(12).fontColor(accent).backgroundColor(selected)
            .onClick(() => this.openOfficial())
        }.width('100%').padding({ left: 15, right: 12, top: 4 })
      }
      if (this.heldSend) {
        Text('发送结果待核对。连接恢复后核对同一消息，避免重复发送。')
          .width('100%').padding(12).fontColor(amber).fontSize(13)
      }
      if (this.thread()?.workflowRun) {
        Button('工作流 · ' + this.thread()?.workflowRun?.workflow + ' · ' + this.thread()?.workflowRun?.step)
          .height(38).fontSize(13).fontColor(accent).backgroundColor(fill)
          .enabled(!this.pending && this.thread()?.workflowRun?.environmentId === this.session.environmentId)
          .onClick(() => this.enterWorkflows(this.thread()?.workflowRun?.runId || ''))
      }
      if (this.thread()?.lastError) {
        Text(this.thread()?.lastError || '').fontColor(amber).fontSize(13).maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').padding(12)
      }
      if (this.queued.length) this.queueView()
      if (this.limited) {
        Button('加载更早消息').height(37).backgroundColor(Color.Transparent).fontColor(accent).fontSize(13)
          .onClick(() => { this.allHistory = true; this.sync() })
      }
      if (this.lines.length) {
        List({ space: 20, scroller: this.scroll }) {
          ForEach(this.lines, (m: TimelineEntry) => {
            ListItem() {
              Row() { this.bubble(m) }.width('100%')
                .justifyContent(m.type === 'user_message' ? FlexAlign.End : FlexAlign.Start)
            }
          }, (m: TimelineEntry) => this.timelineKey(m))
        }.width('100%').layoutWeight(1).padding({ top: 13, bottom: 12, left: 16, right: 16 })
          .onScrollIndex((start: number, end: number) => {
            this.newest = end >= this.lines.length - 1
            if (!this.newest) this.positions.set(this.current, start)
            else this.positions.delete(this.current)
          })
        if (!this.newest) {
          Button('↓ 最新消息').height(34).fontSize(13).backgroundColor(fill).fontColor(accent)
            .onClick(() => this.scroll.scrollEdge(Edge.Bottom))
        }
      } else {
        Column() {
          Text(this.loaded ? '从一条消息开始' : (this.offline ? '尚未取得消息记录' : '正在读取消息…'))
            .fontSize(15).fontColor(grey)
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      }
      Column() { this.composer() }.width('100%').padding({ left: 10, right: 10, bottom: 8, top: 4 })
    }.backgroundColor(paper).height('100%').layoutWeight(1)
  }

  build() {
    Column() {
      if (this.screen === 'loading') {
        LoadingProgress().width(42).color(accent)
      } else if (this.screen === 'pair') {
        this.connectView()
      } else if (this.screen === 'settings') {
        this.settingsView()
      } else if (this.screen === 'workflows') {
        this.workflowView()
      } else if (this.screen === 'secret') {
        this.secretView()
      } else if (this.screen === 'archive') {
        this.archiveView()
      } else if (this.screen === 'workspace' && this.workspaceProject) {
        Workspace({project:this.workspaceProject,session:this.session,
          pullRequests:this.environment?.capabilities?.pullRequests === true,
          issues:this.environment?.capabilities?.issues === true,onExit:() => this.closeWorkspace()})
      } else {
        if (this.creating) {
          this.newView()
        } else {
          Row() {
            if (this.sidebarVisible()) { this.sidebar() }
            if (this.wide && this.sidebarVisible()) {
              Row() { Divider().vertical(true).height('100%').color(line) }
                .width(10).height('100%').justifyContent(FlexAlign.Center)
                .accessibilityText('拖动调整侧栏宽度')
                .gesture(PanGesture({ direction: PanDirection.Horizontal })
                  .onActionStart(() => { this.startWidth = this.paneWidth() })
                  .onActionUpdate((event: GestureEvent) => {
                    this.sidebarWidth = Math.max(220, Math.min(460,
                      Math.min(this.viewportWidth * 0.46, this.startWidth + event.offsetX)))
                  }).onActionEnd(() => this.saveSettings()))
            }
            if (this.current && (this.wide || !this.sidebarOpen)) {
              this.detail()
            } else if (this.wide) {
              Column({ space: 8 }) {
                Text('打开一个会话').fontColor(ink).fontSize(21).fontWeight(FontWeight.Medium)
                Text('从左侧选择会话，或新建一条。').fontSize(14).fontColor(grey)
              }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
            }
          }.layoutWeight(1).width('100%')
        }
        if (this.alertId && !this.creating) {
          Row({ space: 5 }) {
            Text(this.alertText).fontColor(ink).fontSize(13).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Button('查看').height(36).fontSize(13).fontColor(accent).backgroundColor(Color.Transparent)
              .enabled(!this.pending).onClick(() => { this.filterId = ''; this.search = ''; this.listScope = 0; this.open(this.alertId) })
            this.icon('×', '关闭提醒', () => { this.alertId = ''; this.alertText = '' })
          }.width('100%').padding({ left: 14, right: 4 }).backgroundColor(selected)
        }
        if (this.offline || this.feedback || (!this.creating && (this.sidebarOpen || this.wide))) {
          Row({ space: 8 }) {
            Text(this.offline || this.feedback || (this.refreshing ? '正在同步…' : '已连接'))
              .fontSize(12).fontColor(this.offline ? amber : grey).layoutWeight(1).maxLines(3)
            if (!this.creating) {
              Button(this.offline ? '重连' : '刷新').fontSize(12).fontColor(accent).height(38)
                .backgroundColor(Color.Transparent).enabled(!this.refreshing && !this.pending).onClick(() => this.sync())
            }
          }.width('100%').constraintSize({ minHeight: 30 }).padding({ left: 16, right: 8 }).backgroundColor(paper)
        }
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(paper)
      .onAreaChange((old: Area, current: Area) => {
        const width = Number(current.width)
        if (width !== this.viewportWidth) {
          this.viewportWidth = width
          this.wide = width >= 700
        }
      })
  }
}
