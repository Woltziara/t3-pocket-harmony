import { DraftPreview } from './DraftPreview'
import { threadTree, BackgroundPull } from '../Wire'
import { threadLocation, workflowLocation, settingsLocation, remoteDestination } from '../ThreadLinks'
import { supportedLocale, languageLabel } from '../SettingsLocale'
import { i18n } from '@kit.LocalizationKit'
import { McpDocument } from './McpDocument'
import { StepCluster, workflowClusters } from '../Wire'
import { loopbackLink } from './PreviewProtocol'
import { ThreadPreview } from './ThreadPreview'
import { ThreadTools } from './ThreadTools'
import { ThreadGroup } from '../Wire'
import { TaskContext } from './TaskContext'
import { TaskDraft, TaskName, TaskConfig, TaskCreated, TaskLookup, TaskRemote, TaskEmpty, taskLaunch,
  taskClone, repositoryLeaf, newTaskPath, canAddProject, TaskProgress, cloneProgress } from './TaskDraft'
import { taskWrite, sessionPermissions as taskPermissions } from '../Studio'
import { PermissionTable } from './PermissionTable'
import { TaskPicker } from './TaskPicker'
import { ReviewPanel } from './ReviewPanel'
import { AuxiliaryInspector, AuxiliaryAttachment } from './AuxiliaryAttachment'
import { studioRead as queryStudio } from '../Studio'
import { QuoteSelection, assistantQuote, threadReference, toggleThreadSelection, MessageMatch, ThreadSearchInput, ThreadSearchResponse } from '../Wire'
import { DocumentMedia } from './DocumentMedia'
import { documentTarget, inlineParts, RichPart } from '../Markdown'
import { systemShare } from '@kit.ShareKit'
import { uniformTypeDescriptor } from '@kit.ArkData'
import { PairWelcome } from './PairWelcome'
import { Dictation, ReadAloud } from '../Speech'
import { util } from '@kit.ArkTS'
import { common, ConfigurationConstant } from '@kit.AbilityKit'
import { creaseAxis, alignedSplit, bentAxis, foldedAxes, remainingInset, Crease } from '../FoldLayout'
import { display, window, KeyboardAvoidMode } from '@kit.ArkUI'
import { inputMethod, InputMethodListDialog } from '@kit.IMEKit'
import { preferences } from '@kit.ArkData'
import { pasteboard } from '@kit.BasicServicesKit'
import { navigationSlots, groupingMode, ProjectScope, projectScopes, activeProjectScope, scopeName } from '../SettingsIndex'
import { SettingsPanel } from './SettingsPanel'
import { USER_FOLD_HEIGHT, canFoldBody, messageTime, providerLimitRows, SidebarBlock, threadShelves, nextGroupToggles, androidSidebarWidth, androidInspectorWidth, sidebarBesideInspector, workspaceLayout, workspaceWidth, composerLayout, forkAtRun, optionLabel, previewMessages, sideChats, sideChatFork, canStartSideChat, paneWidths, ThreadFork, OptionChoice, ModelControl, modelControls, selectModelOption, modelForSend, providerIcon, elapsedLabel, latestSummary, modelCaption, activityLabel, groupActivity, ApprovalOption, busy, CatalogCommand, Command, createThread, Environment, InputOption, InputQuestion, isApproval, itemState, label, Folder, McpGateway, McpServer, PhotoInfo, ProviderCatalog, StudioCatalog, QueuedRun, RuntimeRequest, SecretField, SecretAnswer, SecretResponse, secretReference, TimelineEntry, Model, pairing, Project, projectCreate, queueText, rank, sendText, Session, Thread, updateTimelineText, visible, WorkflowAction, WorkflowChoice, WorkflowDetail, WorkflowQuestion, WorkflowRun, WorkflowSnapshot, WorkflowStep, WorkflowSummary, workflowChoices, workflowLabel } from '../Wire'
import { WorkSummary, updateWorkSummary } from '../form/WorkSummary'
import { Workspace } from './Workspace'
import { SearchField } from './SearchField'
import { Usage } from './Usage'
import { Terminal } from './Terminal'
import { choose, chooseDocument, Photo, saveDocument, storeQueuedAttachment, readQueuedAttachment, removeQueuedAttachment } from '../Photo'
import { openReminderSettings, notificationAllowed, askNotifications, cancelReminder, notifyLocally, reminderKey } from '../Reminder'
import { spokenText, MarkdownBlock, MarkdownSpan, displayBlocks, markdownInline, markdownLink, studioThreadId } from '../Markdown'
import { OfflineEntry, offlineMatches, SnapshotVersion, PendingSend, TextDelta, appendTextDelta, matchesSend, acceptSnapshot, threadStreamChanged } from '../Recovery'
import { answerSecret, storePastedSecret, CommandRejected, uploadPhoto, addProject, describe, dispatch, downloadAttachment, fetchFeed, fetchFolders, fetchMcp, fetchShell, forget, login, remember, restore, studioRead, subscribe, workflowDetail, workflowOperation } from '../Studio'

interface OrchestrationStreamItem extends TextDelta { kind: string; eventLogId?: string; sequence?: number; event?: StreamEvent }
interface StreamEvent { threadId: string }
interface WorkflowSubscription { changes: boolean }
interface ShellCursor { eventLogId: string; afterSequence: number; requestCompletionMarker: boolean }
interface ThreadCursor extends ShellCursor { threadId: string; acceptTextDeltas: boolean }
interface ReminderRoute { environmentId: string; workspaceKey: string; threadId: string; expiresAt: number }
interface QueueNote { id: string; original: string; text: string; model?:Model; originalModel?:string }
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
const linkColor = $r('app.color.ui_link')
const threadColor = $r('app.color.ui_thread_link')
const runColor = $r('app.color.ui_run')
const failureColor = $r('app.color.ui_failure')
const inlineCode = $r('app.color.ui_inline_code')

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
  @State taskPicker: boolean = false
  @State taskDraft: TaskDraft = new TaskDraft()
  @State taskCloneStatus:string = ''
  @State taskCloneId:string = ''
  private stopTaskClone?:() => void = undefined
  @State taskPhoto?: Photo = undefined
  @State previewTaskPhoto: boolean = false
  @State taskSource: string = ''
  @State taskRoot: string = ''
  @State taskScopes: string[] = []
  @State taskName: string = ''
  @State taskRemote: string = ''
  @State taskDestination: string = ''
  @State pinnedKeys: string[] = []
  @State linkFromStudios: boolean = false
  private taskRequest: number = 0
  private desiredStudioOrigin: string = ''
  private desiredStudioId: string = ''
  @State savedStudios: SavedStudio[] = []
  @State authError: string = ''
  @State busyAuth: boolean = false
  @State wide: boolean = false
  @State projects: Project[] = []
  @State threads: Thread[] = []
  @State recentSearches: string[] = []
  @State @Watch('queryHistory') search: string = ''
  @State historyHits: MessageMatch[] = []
  @State oldMatches: Thread[] = []
  @State searchNote: string = ''
  private queryTimer: number = -1
  private querySequence: number = 0
  private searchDestination: string = ''
  @State selectedIds: string[] = []
  @State filterId: string = ''
  @State current: string = ''
  @State lines: TimelineEntry[] = []
  @State heldSend: boolean = false
  private shellVersion?: SnapshotVersion = undefined
  private feedVersion?: SnapshotVersion = undefined
  @State draft: string = ''
  @State editorLayout: number[] = [0,132,44,44]
  @State editorFocused: boolean = false
  @State openingEditor: boolean = false
  private multiLine: TextAreaController = new TextAreaController()
  private focusTimer: number = -1
  private editorFocusTime: number = 0
  @State keyboardClosedEarly: boolean = false
  private keyboardPicker: CustomDialogController = new CustomDialogController({
    builder: InputMethodListDialog({})
  })
  @State steerableRunId: string = ''
  private composerWidth: number = 308
  @State dictating: boolean = false
  @State transcript: string = ''
  @State reading: string = ''
  @State renaming: boolean = false
  @State renameText: string = ''
  @State canSwitchPermissions: boolean = false
  private dictation: Dictation = new Dictation()
  private reader: ReadAloud = new ReadAloud()
  @State offline: string = ''
  @State feedback: string = ''
  @State pending: boolean = false
  @State loaded: boolean = false
  @State runtimeRequests: RuntimeRequest[] = []
  @State answerDrafts: AnswerDraft[] = []
  @State actionRequest: string = ''
  @State actionUnconfirmed: string = ''
  @State expandedDiff: string = ''
  @State titleExpanded: boolean = false
  @State expandedActivity: string = ''
  @State expandedTool: string = ''
  @State expandedMessage: string = ''
  @State clock: number = Date.now()
  private clockTimer: number = -1
  @State longMessages: string[] = []
  @State measuredMessages: string[] = []
  @State queued: QueuedRun[] = []
  @State outbox: OfflineEntry[] = []
  @State plannedPermission: string = ''
  private draining: boolean = false
  private queuedDrafts: Map<string,QueueNote> = new Map()
  @State selection?: QuoteSelection = undefined
  @State quoteMessage?: TimelineEntry = undefined
  @State queueExpanded: boolean = false
  @State editQueuedId: string = ''
  @State editQueuedText: string = ''
  @State queuedModel?:Model=undefined
  private queuePriorModel:string=''
  private editQueuedOriginal: string = ''
  @State limited: boolean = false
  @State creating: boolean = false
  @State sidebarOpen: boolean = true
  @State fabExpanded: boolean = true
  private sidebarScroll: number = 0
  @State lastProjectTab: string = 'pr'
  private previewBack?:()=>void
  @State watchSource:string=''
  @State previewMode:string='browser'
  @State previewExpanded:boolean=false
  @State linkedPreviewUrl:string=''
  private workspaceBack?: () => void
  private linkedDocument: string = ''
  @State allProjectSources:boolean=false
  @State workspaceMode: string = 'files'
  @State wideSidebarOpen: boolean = true
  @State railExpanded: boolean = false
  @State searchingThreads: boolean = false
  @State docked: boolean = false
  @State sidebarWidth: number = 0
  private hostWindow?: window.Window
  private listening: boolean = false
  private rootWidth: number = 0
  private rootHeight: number = 0
  private rootX: number = 0
  private rootY: number = 0
  private angles: number[] = []
  private bent: boolean[] = []
  @State safeLeft: number = 0
  @State safeRight: number = 0
  @State safeTop: number = 0
  @State safeBottom: number = 0
  @State foldList: number = 0
  @State foldGap: number = 0
  @State viewportWidth: number = 0
  @State viewportHeight: number = 0
  @State sideOpen: boolean = false
  @State sideId: string = ''
  @State previewLines: TimelineEntry[] = []
  @State previewError: string = ''
  private previewId: string = ''
  private previewScroll: Scroller = new Scroller()
  private previewFollow: boolean = true
  @State uiLocale: string = 'zh'
  @State settingsPage: string = ''
  @State sendOnEnter: boolean = false
  @State openAtLast: boolean = false
  @State followUpMode: string = 'steer'
  @State showDiffFiles: boolean = false
  @State hiddenDiff: string = ''
  @State projectGrouping: string = 'repository'
  @State grouped: boolean = true
  @State rowHeight: number = 0
  @State wrapTitles: boolean = false
  @State navigationConfig: string = ''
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
  @State modelPickerOpen: boolean = false
  @State providerFilter: string = ''
  @State modelSearch: string = ''
  @State nextModel?: Model = undefined
  @State canSwitchProvider: boolean = false
  @State pastedFiles: boolean = false
  @State catalogError: string = ''
  private catalogSession: Session | undefined = undefined
  @State mcpError: string = ''
  private prefs: preferences.Preferences | undefined = undefined
  private startWidth: number = 324
  @State listScope: number = 0
  @State newProjectId: string = ''
  @State toggledGroups: string[] = []
  @State title: string = ''
  @State selectedModel: number = 0
  @State reminders: boolean = false
  @State notificationBlocked:boolean=false
  private enablingReminders:boolean=false
  @State alertId: string = ''
  @State alertText: string = ''
  @State newest: boolean = true
  private firstVisible: number = 0
  @State refreshing: boolean = false
  @State connecting: boolean = true
  @State photoUri: string = ''
  @State attachmentName: string = ''
  @State attachmentImage: boolean = false
  @State savingAttachment: boolean = false
  private photos: Map<string,Photo> = new Map()
  private settingsTaskBack?: () => void
  private usageBack?: () => void
  private session: Session = {origin:'',token:''}
  @StorageLink('pocketDeepLink') @Watch('intentChanged') deepIntent:string = ''
  @State spectator:boolean = false
  @State active: boolean = true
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
  @State workflowHistory:string[] = []
  @State workflowStepName:string = ''
  private workflowReturnThread:string = ''
  private workflowThreadOrigin:string = ''
  private workflowThreadStep:string = ''
  @State toolRoute:string = ''
  @State toolThreads:string[] = []
  private toolBack?:() => void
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

  private onBounds = (): void => { this.measureWorkspace() }
  private onPosture = (): void => {
    this.angles = []
    this.bent = []
    this.measureWorkspace()
  }
  private onAngles = (angles: number[]): void => {
    const next = angles.map((angle: number,i: number) => bentAxis(this.bent[i] === true,angle,false))
    this.angles = angles
    if (next.length !== this.bent.length || next.some((value: boolean,i: number) => value !== this.bent[i])) {
      this.measureWorkspace()
    }
  }

  private watchWindow(): void {
    if (this.listening) return
    this.listening = true
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    window.getLastWindow(context).then((host: window.Window) => {
      if (!this.listening) return
      this.hostWindow = host
      host.on('avoidAreaChange',this.onBounds)
      host.on('windowRectChange',this.onBounds)
      this.measureWorkspace()
    }).catch(() => this.measureWorkspace())
    try {
      if (!display.isFoldable()) return
      display.on('foldStatusChange',this.onPosture)
      display.on('foldDisplayModeChange',this.onPosture)
      display.on('foldAngleChange',this.onAngles)
    } catch (_) { this.measureWorkspace() }
  }

  private stopWindow(): void {
    this.listening = false
    this.bent = []
    try { this.hostWindow?.off('avoidAreaChange',this.onBounds) } catch (_) {}
    try { this.hostWindow?.off('windowRectChange',this.onBounds) } catch (_) {}
    try { display.off('foldStatusChange',this.onPosture) } catch (_) {}
    try { display.off('foldDisplayModeChange',this.onPosture) } catch (_) {}
    try { display.off('foldAngleChange',this.onAngles) } catch (_) {}
    this.hostWindow = undefined
  }

  private measureWorkspace(): void {
    if (!this.listening || this.rootWidth <= 0 || this.rootHeight <= 0) return
    const ui = this.getUIContext()
    const host = this.hostWindow
    let left = 0
    let right = 0
    let top = 0
    let bottom = 0
    const creases: Crease[] = []
    if (host) {
      try {
        const props = host.getWindowProperties()
        const rect = props.windowRect
        const types = [window.AvoidAreaType.TYPE_SYSTEM,window.AvoidAreaType.TYPE_CUTOUT,
          window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR]
        for (const type of types) {
          const area = host.getWindowAvoidArea(type)
          left = Math.max(left,remainingInset(ui.px2vp(area.leftRect.width),this.rootX))
          right = Math.max(right,remainingInset(ui.px2vp(area.rightRect.width),
            ui.px2vp(rect.width)-this.rootWidth-this.rootX))
          top = Math.max(top,remainingInset(ui.px2vp(area.topRect.height),this.rootY))
          bottom = Math.max(bottom,remainingInset(ui.px2vp(area.bottomRect.height),
            ui.px2vp(rect.height)-this.rootHeight-this.rootY))
        }
        if (display.isFoldable()) {
          // Factory coordinates can be horizontal even on an upright tri-fold.
          const panel = display.getDisplayByIdSync(props.displayId)
          const region = panel.getLiveCreaseRegion()
          const half = foldedAxes(display.getFoldStatus())
          if (region.displayId === props.displayId) {
            region.creaseRects.forEach((row: display.Rect,i: number) => {
              // The outer (second) axis is on the left in the upright triple viewport.
              const axis = creaseAxis(i,region.creaseRects.length,panel.rotation)
              const angle = axis < this.angles.length ? this.angles[axis] : undefined
              this.bent[axis] = bentAxis(this.bent[axis] === true,angle,half[axis] === true)
              if (this.bent[axis]) creases.push({x:ui.px2vp(row.left-rect.left)-this.rootX-left,
                y:ui.px2vp(row.top-rect.top)-this.rootY-top,width:ui.px2vp(row.width),height:ui.px2vp(row.height)})
            })
          }
        }
      } catch (_) { /* A display can disappear between window and crease queries. */ }
    }
    this.safeLeft = left
    this.safeRight = right
    this.safeTop = top
    this.safeBottom = bottom
    const width = Math.max(0,this.rootWidth-left-right)
    const height = Math.max(0,this.rootHeight-top-bottom)
    const split = alignedSplit(width,height,72,creases)
    if (split.list !== this.foldList || split.gap !== this.foldGap) {
      this.measuredMessages = []
      this.longMessages = []
      this.foldList = split.list
      this.foldGap = split.gap
    }
    this.resizeWorkspace(width,height)
  }

  aboutToAppear(): void {
    this.watchWindow()
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE_WITH_CARET)
    this.loadSettings()
    this.start()
  }
  loadSettings(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      this.prefs = preferences.getPreferencesSync(context, { name: 'pocket-ui' })
      const preference = supportedLocale(String(this.prefs.getSync('uiLanguage','system')))
      const systemLocale = supportedLocale(i18n.System.getSystemLanguage())
      this.uiLocale = preference === 'system' ? (systemLocale === 'system' ? 'en' : systemLocale) : preference
      const recent = this.prefs.getSync('threadSearchHistory', [])
      if (Array.isArray(recent)) this.recentSearches = (recent as string[]).filter((q:string) => typeof q === 'string' && !!q.trim()).slice(0,10)
      this.sidebarWidth = Number(this.prefs.getSync('sidebarWidth', 0))
      this.appearance = Number(this.prefs.getSync('appearance', 0))
      this.sendOnEnter = Boolean(this.prefs.getSync('sendOnEnter', false))
      this.openAtLast = Boolean(this.prefs.getSync('openAtLast', false))
      this.followUpMode = this.prefs.getSync('followUpMode','steer') === 'queue' ? 'queue' : 'steer'
      this.showDiffFiles = Boolean(this.prefs.getSync('showDiffFiles', false))
      this.projectGrouping = groupingMode(String(this.prefs.getSync('projectGrouping','repository')))
      this.grouped = Boolean(this.prefs.getSync('grouped', true))
      this.wrapTitles = Boolean(this.prefs.getSync('wrapTitles', false))
      this.navigationConfig = String(this.prefs.getSync('navigationConfig', ''))
      const height = Number(this.prefs.getSync('rowHeight', 0))
      this.rowHeight = [52, 64, 76].includes(height) ? height : 0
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
      if (this.recentSearches.length) prefs.putSync('threadSearchHistory', this.recentSearches)
      else prefs.deleteSync('threadSearchHistory')
      prefs.putSync('sidebarWidth', this.sidebarWidth)
      prefs.putSync('appearance', this.appearance)
      prefs.putSync('sendOnEnter', this.sendOnEnter)
      prefs.putSync('openAtLast', this.openAtLast)
      prefs.putSync('followUpMode', this.followUpMode)
      prefs.putSync('showDiffFiles', this.showDiffFiles)
      prefs.putSync('projectGrouping',this.projectGrouping)
      prefs.putSync('grouped', this.grouped)
      prefs.putSync('rowHeight', this.rowHeight)
      prefs.putSync('wrapTitles', this.wrapTitles)
      prefs.putSync('navigationConfig', this.navigationConfig)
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
  private resizeWorkspace(width: number,height: number): void {
    if (width !== this.viewportWidth || height !== this.viewportHeight) {
      if (width !== this.viewportWidth) {
        this.measuredMessages = []
        this.longMessages = []
      }
      this.viewportWidth = width
      this.viewportHeight = height
      const layout = workspaceLayout(width,height)
      // A temporary drawer is not the user's saved split-view preference.
      const wasDrawer = this.wide && !this.docked
      this.wide = layout !== 'phone'
      this.docked = layout === 'split'
      if (wasDrawer !== (layout === 'drawer') || this.docked) this.sidebarOpen = !this.current
      this.railExpanded = false
      if (this.showCompanion() && this.active) this.refreshPreview(this.epoch)
    }
  }
  contentWidth(): number {
    return workspaceWidth(this.viewportWidth,this.wide)
  }
  defaultPaneWidth(): number {
    const preferred = this.sidebarWidth || androidSidebarWidth(this.viewportWidth)
    return this.foldList || (this.wide && !this.docked ? Math.min(preferred,this.contentWidth()-48) : preferred)
  }
  filePanel(): boolean {
    return (this.screen === 'workspace' || (this.screen==='preview' && !this.previewExpanded)) && androidInspectorWidth(this.viewportWidth,this.wide) > 0 && !!this.current && !!this.workspaceProject
  }
  showCompanion(): boolean {
    return !(this.foldList && this.sidebarVisible()) && !this.filePanel() && this.sideOpen && !!this.current && this.wide &&
      (!this.sidebarVisible() || this.contentWidth() >= 940)
  }
  paneWidth(): number {
    if (this.foldList) return this.foldList
    return Math.min(this.defaultPaneWidth(),this.contentWidth()-320)
  }
  companionWidth(): number {
    return paneWidths(this.contentWidth(),this.defaultPaneWidth(),this.docked && this.sidebarVisible(),true)[1]
  }
  sidebarVisible(): boolean {
    if (this.filePanel() && !sidebarBesideInspector(this.contentWidth(),this.paneWidth()+this.foldGap,
      androidInspectorWidth(this.viewportWidth,this.wide))) return false
    return !this.current || (this.docked ? this.wideSidebarOpen : this.sidebarOpen)
  }
  toggleSidebar(): void {
    if (this.filePanel() && !this.sidebarVisible()) { this.closeWorkspace(); this.wideSidebarOpen = true; return }
    this.getUIContext().getFocusController().clearFocus()
    if (this.wide && this.docked) {
      this.wideSidebarOpen = !this.wideSidebarOpen
      if (this.showCompanion()) this.refreshPreview(this.epoch)
    } else this.sidebarOpen = !this.sidebarOpen
  }
  onPageHide(): void {
    this.rememberEdit()
    if (!this.active) return
    this.active = false
    this.closeEditor()
    this.stopSpeech()
    clearInterval(this.clockTimer)
    this.clockTimer = -1
    if (this.screen === 'secret') this.closeSecret()
    if (this.screen === 'terminal') this.closeWorkspace()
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
    this.onPosture()
    this.active = true
    this.checkReminderAccess()
    this.environment = undefined
    if (this.screen === 'desk' && !this.refreshing) this.sync()
    if (this.screen === 'workflows') this.watchWorkflows()
  }
  onForegroundChanged(): void {
    if (!this.foreground) this.onPageHide()
    else if (!this.active) this.onPageShow()
  }
  aboutToDisappear(): void { this.stopWindow(); this.onPageHide(); this.epoch++ }
  exitUnknownPage():void {
    this.screen='desk'
    this.feedback=''
    this.open('')
  }

  onBackPress(): boolean {
    if (this.screen==='unknownRoute') { this.exitUnknownPage(); return true }
    if (this.screen==='preview') { if (this.previewBack) this.previewBack(); else this.closeWorkspace(); return true }
    if (this.screen === 'threadTools') { this.toolBack?.(); return true }
    if (this.screen === 'desk' && this.workflowThreadOrigin && this.current === this.workflowThreadStep &&
        !this.editorFocused && !this.creating && !this.pending && !this.searchingThreads && !this.renaming &&
        !this.wideSidebarOpen && !this.selectedIds.length) {
      this.enterWorkflows(this.workflowThreadOrigin)
      return true
    }
    if (this.screen === 'settings' && this.settingsPage === 'scheduled' && this.settingsTaskBack) {
      this.settingsTaskBack()
      return true
    }
    if (this.screen === 'usage' && this.usageBack) { this.usageBack(); return true }
    if (this.screen === 'desk' && this.selectedIds.length) { this.selectedIds = []; return true }
    if (this.quoteMessage) { this.quoteMessage = undefined; this.selection = undefined; return true }
    if (this.railExpanded) { this.railExpanded = false; return true }
    if (this.screen === 'desk' && this.searchingThreads && this.sidebarVisible()) {
      this.search = ''
      this.searchingThreads = false
      return true
    }
    if (this.modelPickerOpen) { this.modelPickerOpen = false; return true }
    if (this.screen === 'desk' && this.wide && !this.docked && this.current && this.sidebarOpen) {
      this.sidebarOpen = false
      return true
    }
    if (this.pending || this.busyAuth) return true
    if (this.screen === 'secret') { this.closeSecret(); return true }
    if ((this.screen === 'git' || this.screen === 'workspace') && this.workspaceBack) { this.workspaceBack(); return true }
    if (this.screen === 'git' || this.screen === 'workspace' || this.screen === 'usage') { this.closeWorkspace(); return true }
    if (this.screen === 'terminal') { this.closeWorkspace(); return true }
    if (this.screen === 'archive') { this.backArchive(); return true }
    if (this.screen === 'pair' && this.updatingPair) { this.cancelPairUpdate(); return true }
    if (this.creating && !this.taskPicker && this.addMode === 'thread' && this.previewTaskPhoto) { this.previewTaskPhoto=false; return true }
    if (this.creating && !this.taskPicker && this.addMode === 'project' && this.taskSource) {
      this.taskSource=this.taskSource === '目标' ? '远端' : ''
      this.feedback=''
      return true
    }
    if (this.creating && this.taskPicker) { this.taskPicker = false; return true }
    if (this.creating) { this.closeNew(); return true }
    if (this.screen === 'workflows') {
      if (!this.workflowSaving) {
        this.workflowBack()
      }
      return true
    }
    if (this.screen === 'settings') {
      if (this.settingsPage) this.settingsPage = this.settingsPage.split('/').slice(0,-1).join('/')
      else this.closeSettings()
      return true
    }
    if (this.dictating) { this.stopSpeech(); return true }
    if (this.renaming) { this.renaming = false; return true }
    if (this.editorFocused || this.openingEditor || this.keyboardClosedEarly) {
      this.getUIContext().getFocusController().clearFocus()
      this.closeEditor()
      return true
    }
    if (this.titleExpanded && (this.wide || !this.sidebarOpen)) {
      this.titleExpanded = false
      return true
    }
    if (this.thread()?.lineage?.sideChat && (this.wide || !this.sidebarOpen)) {
      this.open(this.thread()?.lineage?.parentThreadId || '')
      return true
    }
    if (this.showCompanion()) { this.sideOpen = false; return true }
    if (this.current && !this.wide && !this.sidebarOpen) { this.toggleSidebar(); return true }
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
  disabledStudios(): string[] {
    try {
      const ids = JSON.parse(String(this.prefs?.getSync('disabledStudios','[]') ?? '[]')) as string[]
      return Array.isArray(ids) ? ids : []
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
    try {
      const saved = JSON.parse(String(this.prefs?.getSync('pinnedStudios','[]') ?? '[]')) as string[]
      this.pinnedKeys = Array.isArray(saved) ? saved.filter((key:string) => studios.some((studio:SavedStudio) => studio.key === key)) : []
    } catch (e) { this.pinnedKeys = [] }
    const hidden = this.disabledStudios()
    this.savedStudios = studios.filter((entry:SavedStudio) => entry.key === this.session.workspaceKey || !hidden.includes(entry.key))
      .sort((a: SavedStudio,b: SavedStudio) => Number(this.pinnedKeys.includes(b.key)) - Number(this.pinnedKeys.includes(a.key)))
  }
  async pinStudio(key:string): Promise<void> {
    if (!this.prefs || !this.savedKeys().includes(key)) return
    try {
      const next = this.pinnedKeys.includes(key) ? this.pinnedKeys.filter((id:string) => id !== key) : this.pinnedKeys.concat([key])
      this.prefs.putSync('pinnedStudios',JSON.stringify(next))
      await this.prefs.flush()
      this.pinnedKeys = next
    } catch (e) { this.authError='未能保存置顶环境' }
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
    if (this.disabledStudios().includes(key)) { this.authError = '请先在环境详情重新启用此 Studio'; return }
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
      this.taskPicker=false
      this.authError=''
    } catch (e) { this.authError = (e as Error).message }
    finally { this.busyAuth = false }
  }
  enter(s: Session): void {
    this.desiredStudioOrigin = ''
    this.desiredStudioId = ''
    this.clearTask()
    this.taskPicker=false
    this.linkFromStudios=false
    this.settingsPage = ''
    this.rememberEdit()
    this.selectedIds = []
    this.searchDestination = ''
    this.queuedDrafts.clear()
    this.editQueuedId = ''
    this.quoteMessage = undefined; this.selection = undefined
    this.epoch++
    this.closeStreams()
    this.connecting = true
    this.drafts.clear(); this.photos.clear(); this.positions.clear()
    this.workflowThreadOrigin = ''; this.workflowThreadStep = ''; this.workflowHistory = []
    this.spectator=false; this.current = ''; this.draft = ''; this.showAttachment(undefined); this.lines = []
    this.sideOpen = false
    this.sideId = ''
    this.previewLines = []
    this.previewId = ''
    this.visitThread = ''
    this.toggledGroups = []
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
    this.toggledGroups = []
    try {
      const saved = JSON.parse(String(this.prefs?.getSync('threadGroups:' + s.workspaceKey,'[]') || '[]')) as string[]
      if (Array.isArray(saved)) this.toggledGroups = saved.filter((key: string) => typeof key === 'string').slice(-200)
    } catch (e) {}
    this.sidebarOpen = !this.current
    this.draft = this.readDraft(this.current)
    this.measureDraft()
    this.nextModel = this.readNextModel(this.current)
    this.heldSend = !!this.pendingSend(this.current)
    this.outbox = this.readOutbox(this.current)
    this.restoreOfflineThread()
    this.origin = s.origin
    this.screen = 'desk'
    this.link = ''
    this.authError = ''
    this.sync()
  }
  async pair(): Promise<void> {
    if (this.busyAuth) return
    this.busyAuth = true
    this.authError = ''
    try {
      const wasUpdating = this.updatingPair
      const draft = pairing(this.link)
      const expectedOrigin = this.desiredStudioOrigin
      const expectedId = this.desiredStudioId
      if (expectedOrigin) {
        if (!expectedId || draft.origin !== expectedOrigin) throw new Error('配对地址与选定的 Studio 地址不匹配')
        const probe: Session = {origin:expectedOrigin,token:'',environmentId:expectedId}
        const verified = await describe(probe)
        if (verified.environmentId !== expectedId || expectedId !== this.desiredStudioId ||
          this.desiredStudioOrigin !== expectedOrigin || this.link === '') throw new Error('目标环境已变化，请重试')
      }
      const s = await login(draft)
      if (expectedId && (s.environmentId !== expectedId || s.origin !== expectedOrigin ||
         this.desiredStudioId !== expectedId || this.desiredStudioOrigin !== expectedOrigin)) {
        throw new Error('无法核对配对后的工作区，已保留原连接')
      }
      const sameStudio = wasUpdating && !!this.session.environmentId &&
        this.session.environmentId === s.environmentId && this.session.origin === s.origin
      if (sameStudio && this.session.workspaceKey) {
        await this.prefs?.flush()
        s.workspaceKey = this.session.workspaceKey
      }
      try { await this.rememberStudio(s) } catch (e) {
        this.authError = '未能完整保存新连接，请返回检查原连接'
        return
      }
      this.updatingPair = false
      const returnToStudios = this.linkFromStudios
      this.desiredStudioOrigin = ''
      this.desiredStudioId = ''
      const returnToSettings = wasUpdating && !this.creating &&
        (this.settingsPage === 'environments' || this.settingsPage.startsWith('environments/detail')) && !this.deepIntent
      this.enter(s)
      if (returnToSettings) {
        this.screen='settings'
        this.settingsPage='environments'
      } else if (returnToStudios) {
        this.creating=true; this.addMode='thread'; this.taskPicker=true
      }
      if (wasUpdating && this.creating && this.addMode === 'project') this.browse('~/')
    } catch (e) { this.authError = (e as Error).message }
    finally { this.link=''; this.busyAuth = false }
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
          if (entry.startsWith('outbox:' + drafts)) {
            const queue = JSON.parse(String(this.prefs?.getSync(entry,'[]'))) as OfflineEntry[]
            queue.forEach(row => this.removeOfflineFile(row))
          }
          if (entry.startsWith(drafts) || entry.startsWith(sends) || entry === 'selection:' + key ||
            ['outbox:','cached:','model:','side:','fork:','queue-edit:'].some(prefix => entry.startsWith(prefix + drafts))) {
            this.prefs?.deleteSync(entry)
          }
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
    this.selectedIds = []
    this.searchDestination = ''
    this.queuedDrafts.clear()
    this.editQueuedId = ''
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
    this.settingsPage = ''
    this.screen = 'pair'
  }
  queryHistory(): void {
    clearTimeout(this.queryTimer)
    const seq = ++this.querySequence
    this.historyHits = []
    this.oldMatches = []
    this.searchNote = ''
    const query = this.search.trim().slice(0,200)
    if (query.length < 2 || !this.session.workspaceKey) return
    if (this.offline) { this.searchNote = '离线时仅查本机标题和最近一条消息'; return }
    this.searchNote = '搜索更早的消息…'
    this.queryTimer = setTimeout(() => this.fetchSearchResults(query,seq),250)
  }
  async fetchSearchResults(query: string, seq: number): Promise<void> {
    const session = this.session
    if (seq !== this.querySequence || !this.active) return
    try {
      const payload: ThreadSearchInput = {query:query,limit:50}
      const result = await queryStudio(session,'orchestration.searchThreads',payload) as ThreadSearchResponse
      if (seq !== this.querySequence || session !== this.session || this.search.trim().slice(0,200) !== query) return
      if (!Array.isArray(result.matches)) throw new Error('返回内容无效')
      this.historyHits = result.matches.filter((m: MessageMatch) => !!m.threadId && typeof m.snippet === 'string')
      this.oldMatches = Array.isArray(result.threads) ? result.threads : []
      this.searchNote = ''
    } catch (_) {
      if (seq === this.querySequence && session === this.session) this.searchNote = 'Studio 历史搜索不可用，显示本地结果'
    }
  }
  rows(): Thread[] {
    const ids = new Set<string>(this.threads.map((t: Thread) => t.id))
    const older = (this.oldMatches || []).filter((t: Thread) => !ids.has(t.id))
    const scope = activeProjectScope(this.projects,this.projectGrouping,this.filterId)
    const source = this.threads.concat(older)
    const scoped = scope ? source.filter((row: Thread) => scope.members.includes(row.projectId)) : source
    const rows = visible({projects:this.projects,threads:scoped},scope ? '' : this.filterId,this.search,this.historyHits)
    return this.listScope === 0 ? rows : rows.filter((t: Thread) => rank(t) === this.listScope - 1)
  }
  snippet(t: Thread): string {
    return this.historyHits.find((hit: MessageMatch) => hit.threadId === t.id)?.snippet || t.latestVisibleMessage?.text || ''
  }
  rememberSearch(query: string): void {
    const text = query.trim()
    if (!text) return
    this.recentSearches = [text].concat(this.recentSearches.filter((item: string) => item !== text)).slice(0,10)
    this.saveSettings()
  }
  clearSearches(): void {
    this.recentSearches = []
    this.saveSettings()
  }
  @Builder
  historyRows() {
    Column() {
      Row() {
        Text('最近搜索').fontColor(grey).layoutWeight(1)
        Button('清空').fontColor(accent).backgroundColor(Color.Transparent).id('clear-recent-searches')
          .onClick(() => this.clearSearches())
      }.width('100%')
      List() {
        ForEach(this.recentSearches, (term:string) => {
          ListItem() {
            Text(term).maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).width('100%').height(46)
              .fontColor(ink).onClick(() => { this.search = term })
          }
        }, (term:string) => term)
      }.layoutWeight(1).width('100%')
    }.width('100%').height('100%').padding({left:16,right:16}).alignItems(HorizontalAlign.Start)
  }
  chooseRow(t: Thread): void {
    if (this.selectedIds.length) { this.toggleRow(t.id); return }
    this.rememberSearch(this.search)
    const hit = this.historyHits.find((r: MessageMatch) => r.threadId === t.id)
    const plain = visible({projects:this.projects,threads:[t]},'',this.search)
    this.searchDestination = !plain.length && hit?.messageId ? hit.messageId : ''
    if (!this.threads.some((item: Thread) => item.id === t.id)) this.threads = this.threads.concat([t])
    if (this.current === t.id && this.searchDestination) {
      this.allHistory = true
      this.version = ''
      this.search = ''
      this.sidebarOpen = false
    }
    this.open(t.id)
  }
  toggleRow(id: string): void {
    this.selectedIds = toggleThreadSelection(this.selectedIds,id)
  }
  copyThreadIds(ids: string[], link: boolean): void {
    const env = this.session.environmentId || ''
    const list = ids.map((id: string) => link ? threadReference(env,id) : id).filter((v: string) => !!v)
    if (!list.length) { this.feedback = '缺少环境标识'; return }
    this.copyCode(list.join('\n'),link ? '已复制会话引用' : '已复制会话 ID')
  }
  async batch(type: string, ids: string[]): Promise<void> {
    if (this.pending || this.offline || !this.active || !ids.length) return
    const session = this.session
    this.pending = true
    const done: string[] = []
    try {
      await describe(session)
      const shell = await fetchShell(session,this.current)
      if (this.session !== session || !acceptSnapshot(this.shellVersion,shell)) return
      for (const id of ids) {
        if (!this.active || this.session !== session) break
        const before = this.threads.find((t: Thread) => t.id === id)
        const row = shell.threads.find((t: Thread) => t.id === id && !t.archivedAt && !t.deletedAt)
        if (!before || !row || before.updatedAt !== row.updatedAt || !!row.pinnedAt !== !!before.pinnedAt ||
          (type === 'thread.archive' && (busy(row) || this.queuedDrafts.has('queue-edit:'+this.draftKey(id)) ||
            !!this.readDraft(id) || !!this.pendingSend(id) || this.readOutbox(id).length))) continue
        if (type === 'thread.pin' && row.pinnedAt || type === 'thread.unpin' && !row.pinnedAt) {
          done.push(id)
          continue
        }
        const message: Command = {type:type,threadId:id,commandId:util.generateRandomUUID(),
          createdBy:'user',creationSource:'mobile'}
        await dispatch(session,message)
        if (this.session !== session) return
        done.push(id)
      }
    } catch (_) {
      if (this.session === session) this.feedback = '未收到全部回执，请先刷新再操作'
    } finally {
      if (this.session === session) {
        this.pending = false
        this.selectedIds = this.selectedIds.filter((id: string) => !done.includes(id))
        if (done.length < ids.length) this.feedback = '已确认 '+done.length+'/'+ids.length+' 条，其余有草稿、已改变或待核对'
        this.sync()
      }
    }
  }
  confirmListArchive(ids: string[]): void {
    const copy = ids.slice()
    const session = this.session
    this.getUIContext().showAlertDialog({title:'归档所选会话？',message:'选中 ' + copy.length + ' 条。正在运行或已有草稿的会话会跳过。',
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'确认归档',action:() => { if (session === this.session) this.batch('thread.archive',copy) }}})
  }
  showThreadTools(route:string,ids:string[]):void {
    if (!ids.length || this.offline || this.pending) return
    this.toolRoute=route
    this.toolThreads=ids.slice()
    this.screen='threadTools'
  }
  leaveThreadTools(): void {
    this.toolBack=undefined
    this.toolThreads=[]
    this.selectedIds=[]
    this.screen='desk'
    this.sync()
  }

  reviewHandler(id:string,epoch:number):(branch:string) => Promise<void> {
    return (branch:string) => this.reviewBranch(id,epoch,branch)
  }

  async reviewBranch(id:string,generation:number,branch:string):Promise<void> {
    const session=this.session
    if (!branch || this.screen !== 'git' || this.current!==id || generation!==this.epoch) throw new Error('会话已变化')
    const shell=await fetchShell(session,id)
    const row=shell.threads.find((t:Thread) => t.id===id && !t.archivedAt && !t.deletedAt)
    if (this.session!==session || !row || this.screen!=='git' || this.current!==id || generation!==this.epoch ||
        (row.worktreePath || '') !== (this.thread()?.worktreePath || '')) throw new Error('工作区已变化，请刷新')
    if (row.branch===branch) return
    const command:Command={type:'thread.metadata.update',commandId:util.generateRandomUUID(),threadId:id,
      createdBy:'user',creationSource:'mobile',branch:branch,expectedWorktreePath:row.worktreePath || null,expectedBranch:row.branch || null}
    await dispatch(session,command)
  }

  @Builder
  listActions(ids: string[]) {
    Menu() {
      MenuItem({content:'加入分组'}).enabled(!this.offline && !this.pending).onClick(() => this.showThreadTools('加入分组',ids))
      if (ids.length === 1) {
        MenuItem({content:'选择会话'}).onClick(() => this.toggleRow(ids[0]))
      }
      MenuItem({content:'复制会话引用'}).onClick(() => this.copyThreadIds(ids,true))
      MenuItem({content:'复制会话 ID'}).onClick(() => this.copyThreadIds(ids,false))
      MenuItem({content:'置顶'}).enabled(!this.offline && !this.pending).onClick(() => this.batch('thread.pin',ids))
      MenuItem({content:'取消置顶'}).enabled(!this.offline && !this.pending).onClick(() => this.batch('thread.unpin',ids))
      MenuItem({content:'归档'}).enabled(!this.offline && !this.pending).onClick(() => this.confirmListArchive(ids))
    }
  }
  @Builder
  swipeSelect(t: Thread) {
    Button('多选',{type:ButtonType.Normal}).height(48).backgroundColor(accent).fontColor(onAccent)
      .onClick(() => this.toggleRow(t.id))
  }
  @Builder
  swipeEnd(t: Thread) {
    Row({space:6}) {
      Button(t.pinnedAt ? '取消置顶' : '置顶',{type:ButtonType.Normal}).height(48).enabled(!this.offline && !this.pending)
        .onClick(() => this.batch(t.pinnedAt ? 'thread.unpin' : 'thread.pin',[t.id]))
      Button('归档',{type:ButtonType.Normal}).height(48).enabled(!this.offline && !this.pending)
        .onClick(() => this.confirmListArchive([t.id]))
    }
  }
  @Builder
  selectionBar() {
    Row({space:6}) {
      Button('取消').backgroundColor(Color.Transparent).fontColor(ink).onClick(() => { this.selectedIds = [] })
      Text('已选 ' + this.selectedIds.length).fontSize(14).fontColor(ink).layoutWeight(1)
      Button('全选').backgroundColor(Color.Transparent).fontColor(accent)
        .onClick(() => { this.selectedIds = this.rows().map((t: Thread) => t.id) })
      Button('⋯').height(44).width(44).padding(0).fontSize(21).fontColor(ink).backgroundColor(Color.Transparent)
        .accessibilityText('批量操作').bindMenu(this.listActions(this.selectedIds))
    }.width('100%').height(52)
  }
  sidebarBlocks(): SidebarBlock[] {
    const blocks = threadShelves(this.rows(),this.toggledGroups,Date.now())
    if (this.grouped) return blocks
    return blocks.map((block: SidebarBlock) => {
      return {key:block.key, name:'', items:block.items, section:block.section,
        collapsed:false, partial:block.partial, first:block.first} as SidebarBlock
    })
  }

  toggleGroup(key: string): void {
    this.toggledGroups = nextGroupToggles(this.toggledGroups,key)
    try {
      this.prefs?.putSync('threadGroups:' + this.session.workspaceKey,JSON.stringify(this.toggledGroups))
      this.prefs?.flush().catch(() => { this.feedback = '分组状态未保存' })
    } catch (e) { this.feedback = '分组状态未保存' }
  }

  @Builder
  groupActions(block: SidebarBlock) {
    Menu() {
      if (block.items[0]?.group?.id) {
        MenuItem({content:'编辑分组'}).enabled(!this.pending && !this.offline)
          .onClick(() => this.showThreadTools('编辑分组',this.threads.filter((row:Thread) =>
            row.group?.id === block.items[0]?.group?.id && !row.archivedAt && !row.deletedAt).map((row:Thread) => row.id)))
      }
      MenuItem({content:block.collapsed ? '展开分组' : '折叠分组'}).onClick(() => this.toggleGroup(block.key))
      ForEach(this.projects.filter((project: Project) => block.items.some((t: Thread) => t.projectId === project.id)),
        (project: Project) => {
          MenuItem({content:'只看项目 · ' + project.title})
            .onClick(() => { this.filterId = project.id })
          MenuItem({content:'项目文件 · ' + project.title}).enabled(!this.offline && !this.pending)
            .onClick(() => this.openWorkspace(project.id))
        }, (project: Project) => project.id + project.title)
    }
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
      if (provider.enabled !== true || provider.installed === false || provider.auth?.status === 'unauthenticated' ||
        provider.availability === 'unavailable') continue
      for (const model of provider.models ?? []) {
        if (model.slug && !model.isLegacy) add({instanceId:provider.instanceId,model:model.slug})
      }
    }
    if (this.studioProviders.length) return found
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
    this.searchingThreads = false
    this.railExpanded = false
    if (this.alertId === id) this.alertId = this.alertText = ''
    if (this.current === id) { this.sync(); return }
    this.stopThread?.()
    this.stopThread = undefined
    this.streamThread = ''
    this.overlaySequence = -1
    this.threadStreamRetryAt = 0
    if (this.current) this.drafts.set(this.current,this.draft)
    const previous = this.thread()
    const target = this.threads.find(row => row.id === id)
    if (target?.lineage?.sideChat) {
      this.sideId = id
      this.sideOpen = true
    } else if (previous?.lineage?.parentThreadId !== id || !previous?.lineage?.sideChat) {
      this.sideId = ''
      this.sideOpen = false
    }
    this.previewId = ''
    this.previewLines = []
    this.rememberEdit()
    this.selection = undefined
    this.quoteMessage = undefined
    this.workflowThreadOrigin = ''
    this.workflowThreadStep = ''
    this.current = id
    this.visitThread = id
    this.resetRuntime()
    try {
      this.prefs?.putSync('selection:' + this.session.workspaceKey,id)
      this.prefs?.flush().catch(() => {})
    } catch (e) {}
    this.feedVersion = undefined
    this.heldSend = !!this.pendingSend(id)
    this.outbox = this.readOutbox(id)
    this.showAttachment(this.photos.get(id))
    this.draft = this.readDraft(id)
    this.measureDraft()
    this.feedback = ''
    this.lines = []
    this.loaded = false
    this.limited = false
    this.allHistory = !!this.searchDestination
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
  applyLiveText(delta: OrchestrationStreamItem): void {
    const sequence = delta.sequence
    if (sequence === undefined || sequence <= Math.max(this.feedVersion?.snapshotSequence ?? -1,this.overlaySequence)) return
    const records: TimelineEntry[] = []
    for (const row of this.lines) {
      if (row.activity) records.push(...row.activity)
      else records.push(row)
    }
    const target = records.find((row: TimelineEntry) => row.ownMessage && row.originThread === this.current &&
      (delta.target === 'message' ? row.type === 'assistant_message' && row.messageId === delta.id &&
        (!delta.mirrorItemId || row.itemId === delta.mirrorItemId) :
        !!(delta.mirrorItemId || delta.id) && row.itemId === (delta.mirrorItemId || delta.id) &&
        (row.type === 'reasoning' || row.type === 'proposed_plan')))
    if (!target || !target.streaming) return
    const text = appendTextDelta(target.text,delta)
    if (text === undefined) return
    this.overlaySequence = sequence
    const updated = updateTimelineText(target,text,delta.done !== true)
    this.lines = groupActivity(records.map((row: TimelineEntry) => row.key === target.key ? updated : row))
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
        try {
          const access=await taskPermissions(session)
          if (run!==this.epoch || this.session!==session) return
          this.spectator = access.includes('orchestration:read') && !access.includes('orchestration:operate')
        } catch (error) {
          if (run!==this.epoch || this.session!==session) return
        }
      }
      const shell = await fetchShell(session,id)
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
      if (this.thread()?.lineage?.sideChat && this.sideId !== id) {
        this.sideId = id
        this.sideOpen = true
      }
      this.publishWorkSummary()
      if (this.openIncoming()) return
      if (this.openReminder()) return
      const t = this.thread()
      if (id && (!t || t.deletedAt || t.archivedAt)) {
        if (this.outbox.length) {
          this.offline = '会话已归档或移除，离线消息已暂停'
          return
        }
        if (this.pending) return
        this.open('')
        this.feedback = '会话已归档或移除，请选择其他会话'
        return
      }
      if (t && (force || !this.loaded || t.updatedAt !== this.version || busy(t) || this.heldSend || this.outbox.length)) {
        const data = await fetchFeed(this.session,id,this.allHistory || this.outbox.some(row => row.attempted))
        if (run !== this.epoch) return
        if (this.shellVersion?.eventLogId && data.eventLogId && data.eventLogId !== this.shellVersion.eventLogId) {
          throw new Error('会话记录和列表属于不同的 Studio 日志，正在重新读取')
        }
        if (!acceptSnapshot(this.feedVersion,data)) throw new Error('Studio 返回了较早的会话记录，等待重新同步')
        this.feedVersion = data
        await this.confirmPendingFromHistory(id,data.localUserMessageIds)
        if (run !== this.epoch) return
        await this.reconcileOutbox(data.localUserMessageIds)
        if (run !== this.epoch) return
        const initial = !this.loaded
        const follow = this.newest
        if ((data.snapshotSequence ?? -1) >= this.overlaySequence) {
          const next = groupActivity(data.lines)
          if (this.expandedActivity && !next.some((row: TimelineEntry) => row.key === this.expandedActivity)) {
            const old = this.lines.find((row: TimelineEntry) => row.key === this.expandedActivity)
            const overlap = new Set((old?.activity ?? []).map((row: TimelineEntry) => row.key))
            const match = next.find((row: TimelineEntry) =>
              row.activity?.some((item: TimelineEntry) => overlap.has(item.key)))
            this.expandedActivity = match?.key || ''
            if (!match?.activity?.some((item: TimelineEntry) => item.key === this.expandedTool)) this.expandedTool = ''
          }
          this.lines = next
        }
        const timed = this.lines.some((row: TimelineEntry) => row.type === 'subagent' && row.state === 'running')
        if (timed && this.clockTimer === -1) {
          this.clock = Date.now()
          this.clockTimer = setInterval(() => { this.clock = Date.now() },1000)
        } else if (!timed && this.clockTimer !== -1) {
          clearInterval(this.clockTimer)
          this.clockTimer = -1
        }
        this.runtimeRequests = data.runtimeRequests
        this.queued = data.queued
        this.steerableRunId = data.steerableRunId
        this.canSwitchProvider = data.canSwitchProvider
        this.canSwitchPermissions = data.canSwitchPermissions
        const requestId = t.pendingRuntimeRequest?.id || ''
        if (requestId !== this.actionRequest) {
          this.actionRequest = requestId
          this.answerDrafts = []
        }
        this.limited = data.limited
        this.version = t.updatedAt
        this.loaded = true
        if (initial) this.rememberOfflineThread(t)
        const saved = this.positions.get(id)
        setTimeout(() => {
          if (run !== this.epoch || !this.lines.length) return
          if (this.searchDestination) {
            const found = this.lines.findIndex((row: TimelineEntry) => row.messageId === this.searchDestination)
            this.searchDestination = ''
            if (found >= 0) this.scroll.scrollToIndex(found,false,ScrollAlign.START)
            else this.feedback = '已打开会话，匹配消息不在可用记录内'
          } else if (initial && saved !== undefined) this.scroll.scrollToIndex(Math.min(saved,this.lines.length-1))
          else if (initial && this.openAtLast && this.newest) {
            let lastUser = this.lines.length - 1
            while (lastUser >= 0 && this.lines[lastUser].type !== 'user_message') lastUser--
            if (lastUser >= 0) {
              this.newest = false
              this.scroll.scrollToIndex(lastUser,false,ScrollAlign.START)
            } else if (follow) this.scroll.scrollEdge(Edge.Bottom)
          }
          else if (follow && this.newest && !this.expandedActivity && !this.expandedMessage) this.scroll.scrollEdge(Edge.Bottom)
        },80)
      }
      this.retries = 0
      this.offline = ''
      this.connecting = false
      this.watchServer(shell,id)
      if (t && this.loaded && !this.pending && !this.heldSend && !this.draining) {
        if (this.plannedPermission && !busy(t) && !this.queued.length && !t.pendingRuntimeRequest && !this.outbox.length) {
          const mode = this.plannedPermission
          this.plannedPermission = ''
          this.applyPermission(t,mode)
        } else if (this.outbox.length) {
          this.drainOutbox(t)
        }
      }
      if (this.showCompanion()) this.refreshPreview(run)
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
    this.stopSpeech()
    this.renaming = false
    this.steerableRunId = ''
    this.closeEditor()
    this.canSwitchPermissions = false
    this.plannedPermission = ''
    this.outbox = []
    this.modelPickerOpen = false
    this.canSwitchProvider = false
    this.nextModel = this.readNextModel(this.current)
    this.titleExpanded = false
    this.expandedMessage = ''
    this.longMessages = []
    this.measuredMessages = []
    clearInterval(this.clockTimer)
    this.clockTimer = -1
    this.runtimeRequests = []
    this.answerDrafts = []
    this.actionRequest = ''
    this.expandedDiff = ''
    this.hiddenDiff = ''
    this.expandedActivity = ''
    this.expandedTool = ''
    this.queued = []
    this.queueExpanded = false
    this.editQueuedId = ''
    this.editQueuedText = ''
    this.editQueuedOriginal = ''
    this.queuedModel=undefined
    this.queuePriorModel=''
    this.recallEdit()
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
  canStopAgent(command:Command):boolean {
    if (command.type!=='run.interrupt' || this.screen!=='threadTools' ||
        !['子代理','后台工作'].includes(this.toolRoute) || !this.environment?.capabilities?.threadStop) return false
    return threadTree(this.toolThreads[0],this.threads).some((item:Thread) =>
      item.id===command.threadId && !!item.activeRunId && item.activeRunId===command.runId &&
      !item.workflowRun && !item.latestRunStopRequested)
  }

  stopAgent(item:Thread):void {
    const command:Command={type:'run.interrupt',commandId:util.generateRandomUUID(),threadId:item.id,
      runId:item.activeRunId,createdBy:'user',creationSource:'mobile'}
    if (this.canStopAgent(command)) this.confirmThreadControl(command,'停止子代理？',item.title)
  }

  rememberEdit(): void {
    if (!this.current || !this.editQueuedId || !this.session.workspaceKey) return
    const note: QueueNote = {id:this.editQueuedId,original:this.editQueuedOriginal,text:this.editQueuedText,
      model:this.queuedModel,originalModel:this.queuePriorModel}
    const key = 'queue-edit:' + this.draftKey(this.current)
    this.queuedDrafts.set(key,note)
    try {
      this.prefs?.putSync(key,JSON.stringify(note))
      this.prefs?.flush().catch(() => { this.feedback = '队列草稿尚未保存到设备' })
    } catch (_) { this.feedback = '队列草稿尚未保存到设备' }
  }
  recallEdit(): void {
    if (!this.current || !this.session.workspaceKey) return
    const key = 'queue-edit:' + this.draftKey(this.current)
    try {
      const saved = this.queuedDrafts.get(key) || JSON.parse(String(this.prefs?.getSync(key,'null') || 'null')) as QueueNote
      if (!saved?.id || typeof saved.text !== 'string' || typeof saved.original !== 'string') return
      this.editQueuedId = saved.id
      this.editQueuedOriginal = saved.original
      this.queuedModel=saved.model?.instanceId && saved.model.model ? saved.model : undefined
      this.queuePriorModel=saved.originalModel || ''
      this.editQueuedText = saved.text
      this.queueExpanded = true
    } catch (_) { this.feedback = '队列草稿未能读取' }
  }
  discardEdit(): void {
    const key = 'queue-edit:' + this.draftKey(this.current)
    this.queuedDrafts.delete(key)
    this.editQueuedId = ''
    this.editQueuedOriginal = ''
    this.queuedModel=undefined
    this.queuePriorModel=''
    this.editQueuedText = ''
    try {
      this.prefs?.deleteSync(key)
      this.prefs?.flush().catch(() => { this.feedback = '队列草稿清理未完成' })
    } catch (_) { this.feedback = '队列草稿清理未完成' }
  }
  editQueue(row: QueuedRun): void {
    if (this.editQueuedId) {
      if (this.editQueuedId !== row.id) this.feedback = '请先保存或放弃正在编辑的排队消息'
      this.queueExpanded = true
      return
    }
    if (row.guest || row.text === undefined) return
    this.queueExpanded = true
    this.editQueuedId = row.id
    this.editQueuedOriginal = row.text
    this.queuedModel=row.modelSelection
    this.queuePriorModel=JSON.stringify(row.modelSelection ?? null)
    this.editQueuedText = row.text
    this.rememberEdit()
  }
  moveQueued(row: QueuedRun, step: number): void {
    const index = this.queued.findIndex((item: QueuedRun) => item.id === row.id)
    const target = index + step
    if (index < 0 || target < 0 || target >= this.queued.length || this.pending || this.offline) return
    const before = step < 0 ? this.queued[target] : this.queued[target + 1]
    this.sendThreadControl({type:'queued-run.reorder',createdBy:'user',creationSource:'mobile',commandId:util.generateRandomUUID(),threadId:this.current,
      runId:row.id,beforeRunId:before?.id ?? null})
  }
  queueControl(row: QueuedRun, type: string, label: string): void {
    if (this.editQueuedId === row.id && type !== 'queued-run.edit') {
      this.feedback = '请先保存或放弃草稿，再开始或取消该运行'
      return
    }
    if (type === 'queued-run.edit' && (row.guest || row.id !== this.editQueuedId || !this.editQueuedText.trim())) return
    if (type === 'queued-run.edit' && /^\/(?:side|btw)(?=\s|$)/i.test(this.editQueuedText.trim())) {
      this.feedback = '排队消息不能改为侧聊，请在输入框发起侧聊'
      return
    }
    const command: Command = {type:type, commandId:util.generateRandomUUID(), threadId:this.current,
      runId:row.id,createdBy:'user',creationSource:'mobile',
      text:type === 'queued-run.edit' ? this.editQueuedText : undefined,
      modelSelection:type==='queued-run.edit' && this.queuePriorModel &&
        this.queuePriorModel!==JSON.stringify(this.queuedModel ?? null) ? this.queuedModel : undefined}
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
    const child=this.canStopAgent(command)
    if (!target || this.pending || this.offline || !this.active || (!child && command.threadId !== this.current) ||
        this.actionUnconfirmed === target) return
    const session = this.session
    this.pending = true
    let sent = false
    try {
      await describe(session)
      if (child && !(await taskPermissions(session)).includes('orchestration:operate')) return
      const shell = await fetchShell(session,command.threadId)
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
          (queued.guest || queued.text !== this.editQueuedOriginal || this.editQueuedId !== queued.id ||
            (this.queuePriorModel && JSON.stringify(queued.modelSelection ?? null)!==this.queuePriorModel) ||
            command.text !== this.editQueuedText ||
            (command.modelSelection && JSON.stringify(command.modelSelection)!==JSON.stringify(this.queuedModel))))) {
          throw new Error('队列或消息已改变，请刷新后重试')
        }
      } else if (fresh.activeRunId !== command.runId || fresh.latestRunStopRequested) {
        throw new Error('活动运行已改变，请刷新')
      }
      if (session !== this.session || !this.active) return
      if (child) {
        if (!this.canStopAgent(command) || fresh.workflowRun ||
          !threadTree(this.toolThreads[0],shell.threads).some((item:Thread) => item.id===command.threadId)) return
      } else if (command.threadId !== this.current) return
      sent = true
      await dispatch(session,command)
      if (!command.type.startsWith('queued-run.')) this.actionUnconfirmed = target
      if (command.type === 'queued-run.edit' && session === this.session && this.current === command.threadId &&
        this.editQueuedId === target && command.text === this.editQueuedText) this.discardEdit()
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
  async checkReminderAccess():Promise<void> {
    try { this.notificationBlocked=!await notificationAllowed() }
    catch (_) { this.notificationBlocked=true }
  }
  async manageReminders():Promise<void> {
    const context=this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      await openReminderSettings(context)
      await this.checkReminderAccess()
    } catch (_) {
      this.feedback='可在手机设置 → 通知和状态栏 → 应用通知中设置权限'
    }
  }
  async toggleReminders(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    if (this.enablingReminders) return
    if (this.reminders) {
      this.reminders = false
      await cancelReminder()
    } else {
      this.enablingReminders=true
      try { this.reminders = await askNotifications(context) } catch (e) { this.reminders = false }
      finally { this.enablingReminders=false }
      this.notificationBlocked=!this.reminders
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
  intentChanged():void {
    if (this.deepIntent && this.active && !this.refreshing && !this.pending && this.screen==='desk' && this.session.token) this.sync()
  }

  openIncoming():boolean {
    if (!this.deepIntent || this.pending || this.screen !== 'desk') return false
    const destination=remoteDestination(this.deepIntent)
    if (destination) {
      this.deepIntent=''
      if (this.creating || this.busyAuth || this.offline || this.taskPicker) {
        this.feedback='请完成当前草稿并确认环境在线后重新打开链接'
        return false
      }
      if (this.session.environmentId!==destination.environment || !repositoryLeaf(destination.url)) {
        this.feedback='请检查项目仓库地址和已配对的目标环境'
        return false
      }
      this.startNew()
      this.addMode='project'
      this.loadTaskSources(destination.url)
      return false
    }
    const page=settingsLocation(this.deepIntent)
    if (page) {
      this.deepIntent=''
      this.settingsPage=page
      this.feedback=''
      if (page==='environments') {
        this.beginPairUpdate()
      } else {
        this.screen='settings'
        this.epoch++
        clearTimeout(this.timer)
        this.closeStreams()
      }
      return true
    }
    const workflow=workflowLocation(this.deepIntent)
    const link=workflow || threadLocation(this.deepIntent)
    this.deepIntent=''
    if (!link) { this.screen='unknownRoute'; return true }
    if (link.environment && link.environment!==this.session.environmentId) {
      this.feedback='链接属于另一个环境。请在设置中切换到已配对的环境再打开链接。'
      return false
    }
    if (workflow) { this.enterWorkflows(workflow.id); return true }
    const thread=this.threads.find((row:Thread) => row.id===link.id && !row.archivedAt && !row.deletedAt)
    if (!thread) { this.feedback='找不到该会话，可能已归档或移除'; return false }
    if (this.current===thread.id) { this.sidebarOpen=false; return false }
    this.open(thread.id)
    return true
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
      this.environment = snapshot.environment
      this.pastedFiles = snapshot.pastedSecretFiles === true
      this.catalogError = ''
    } catch (e) {
      if (this.session === session) this.catalogError = 'Studio 未向当前连接提供目录'
    }
  }
  threadProvider(): ProviderCatalog | undefined {
    return this.studioProviders.find((provider: ProviderCatalog) => provider.instanceId === this.thread()?.modelSelection?.instanceId)
  }
  composerModel(): Model | undefined {
    return this.nextModel ?? this.thread()?.modelSelection
  }

  readNextModel(id: string): Model | undefined {
    if (!id || !this.session.workspaceKey) return undefined
    try {
      const raw = this.prefs?.getSync('model:' + this.draftKey(id),'') as string
      if (!raw) return undefined
      const model = JSON.parse(raw) as Model
      if (model.instanceId && model.model) return model
    } catch (e) {}
    return undefined
  }

  stageModel(model?: Model): void {
    this.nextModel = model
    const key = 'model:' + this.draftKey(this.current)
    try {
      if (model) this.prefs?.putSync(key,JSON.stringify(model))
      else this.prefs?.deleteSync(key)
      this.prefs?.flush().catch(() => { this.feedback = '本次模型选择未保存到设备' })
    } catch (e) { this.feedback = '本次模型选择未保存到设备' }
  }

  chooseModel(model: Model): void {
    const thread = this.thread()
    if (!thread || !this.loaded || this.pending || this.heldSend || this.offline) return
    if (thread.modelSelection.instanceId !== model.instanceId) {
      if (!this.canSwitchProvider) return
      this.stageModel(model)
      this.feedback = '下次发送或排队时切换到 ' + modelCaption(model).name
      return
    }
    this.stageModel()
    if (JSON.stringify(model) === JSON.stringify(thread.modelSelection)) return
    const command: Command = {
      type:'thread.model-selection.set', commandId:util.generateRandomUUID(), threadId:thread.id,
      createdBy:'user', creationSource:'mobile', modelSelection:model
    }
    this.updateThread(command,thread)
  }

  permissionLabel(mode: string): string {
    if (mode === 'approval-required') return '需审批'
    if (mode === 'auto-accept-edits') return '自动接受编辑'
    if (mode === 'auto') return '自动'
    if (mode === 'full-access') return '完全访问'
    return mode
  }

  applyPermission(thread: Thread, mode: string): void {
    if (!this.threadProvider()?.supportedRuntimeModes?.includes(mode)) {
      this.feedback = '当前提供方不支持所选权限模式'
      return
    }
    const message: Command = {type:'thread.runtime-mode.set',commandId:util.generateRandomUUID(),threadId:thread.id,
      createdBy:'user',creationSource:'mobile',runtimeMode:mode}
    this.updateThread(message,thread)
  }

  setThreadPreference(field: string,value: string): void {
    const thread = this.thread()
    if (!thread || this.pending || this.offline || this.heldSend || this.outbox.length) return
    if (field === 'thread.interaction-mode.set' && ['default','plan'].includes(value)) {
      const message: Command = {type:field,commandId:util.generateRandomUUID(),threadId:thread.id,
        createdBy:'user',creationSource:'mobile',interactionMode:value}
      this.updateThread(message,thread)
    } else if (field === 'thread.runtime-mode.set' && this.threadProvider()?.supportedRuntimeModes?.includes(value)) {
      if (value === thread.runtimeMode) { this.plannedPermission = ''; return }
      const wait = (busy(thread) && !this.canSwitchPermissions) || this.queued.length > 0
      this.getUIContext().showAlertDialog({title:'切换权限模式',
        message:this.permissionLabel(value) + (wait ? ' · 等本会话运行和队列结束后生效' : ''),
        primaryButton:{value:'返回',action:() => {}},
        secondaryButton:{value:'确认',action:() => {
          if (this.current !== thread.id) return
          this.plannedPermission = wait ? value : ''
          if (!wait) this.applyPermission(thread,value)
        }}})
    }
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
      const snapshot = await fetchShell(session,expected.id)
      const fresh = snapshot.threads.find((row: Thread) => row.id === expected.id && !row.deletedAt && !row.archivedAt)
      if (!fresh || !acceptSnapshot(this.shellVersion,snapshot) || this.session !== session ||
          !this.active || message.threadId !== this.current ||
          (message.type === 'thread.metadata.update' && fresh.title !== expected.title) ||
          (message.type === 'thread.model-selection.set'
            ? fresh.modelSelection.instanceId !== message.modelSelection?.instanceId ||
              JSON.stringify(fresh.modelSelection) !== JSON.stringify(expected.modelSelection)
            : message.type === 'thread.runtime-mode.set' ?
              fresh.runtimeMode !== expected.runtimeMode || fresh.modelSelection.instanceId !== expected.modelSelection.instanceId ||
              (busy(fresh) && !this.canSwitchPermissions)
              : message.type === 'thread.interaction-mode.set' && fresh.interactionMode !== expected.interactionMode)) {
        throw new Error('会话状态已改变，请刷新后重试')
      }
      await dispatch(session,message)
      this.feedback = message.type === 'thread.model-selection.set' ? 'Studio 已确认模型修改' : 'Studio 已确认会话修改'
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
    this.expandedActivity = ''
    this.expandedTool = ''
    this.archiveLines = []
    const opts: ArchiveOptions = {compactShell:false}
    try {
      if (id) {
        const data = await fetchFeed(session,id,true)
        if (generation === this.archiveRevision) this.archiveLines = groupActivity(data.lines)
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
      if (this.settingsPage === 'archive') { this.screen = 'settings'; return }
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
      this.settingsPage = ''
      this.backArchive()
      this.feedback = 'Studio 已恢复会话'
      this.open(id)
    } catch (e) { this.archiveError = (e as Error).message }
    finally { this.pending = false; this.archiveBusy = false }
  }
  showPreview(mode:string,initialUrl:string=''):void {
    const thread=this.thread()
    if (!thread || this.offline || this.pending) return
    this.openWorkspace(thread.projectId)
    if (this.screen==='workspace') { this.linkedPreviewUrl=initialUrl; this.previewExpanded=false; this.previewMode=mode; this.screen='preview' }
  }

  openTerminal(): void {
    const thread = this.thread()
    const project = this.projects.find(row => row.id === thread?.projectId)
    if (!thread || !project?.workspaceRoot || this.offline || this.pending) {
      this.feedback = '当前会话没有可用的项目目录'
      return
    }
    this.stopSpeech()
    this.openWorkspace(project.id)
    this.screen = 'terminal'
  }

  rememberProjectTab(mode: string): void {
    if (mode === 'pr' || mode === 'issues') this.lastProjectTab = mode
  }

  openProjectTab(mode: string): void {
    const selected = this.filterId || this.thread()?.projectId
    const sources = this.projects.filter((project:Project) => !!project.workspaceRoot && !project.archivedAt)
    const id = selected || sources[0]?.id || ''
    if (!id || !this.projects.some(project => project.id === id && project.workspaceRoot)) {
      this.feedback = '请先在会话列表选择项目'
      return
    }
    this.openWorkspace(id,mode)
    this.allProjectSources=this.screen==='workspace' && !selected && sources.length > 1
  }
  openUsage(): void {
    if (this.pending || this.offline) return
    this.getUIContext().getFocusController().clearFocus()
    this.epoch++
    this.refreshing = false
    clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'usage'
  }
  openWorkspace(projectId: string, mode: string = 'files', path: string = ''): void {
    const project = this.projects.find((row: Project) => row.id === projectId)
    if (!project?.workspaceRoot || this.offline || this.pending) return
    this.allProjectSources=false
    this.rememberProjectTab(mode)
    this.linkedDocument = path
    this.workspaceMode = mode
    const tree = this.thread()?.projectId === projectId ? this.thread()?.worktreePath : undefined
    this.workspaceProject = tree && mode === 'files' ?
      {id:project.id,title:project.title,workspaceRoot:tree,defaultModelSelection:project.defaultModelSelection} as Project : project
    this.epoch++
    this.refreshing = false
    clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'workspace'
  }
  showWatch(item:BackgroundPull):void {
    const projectId=this.thread()?.projectId
    if (!projectId || (item.projectId && item.projectId!==projectId) || !this.environment?.capabilities?.pullRequests) {
      this.feedback='当前项目无法打开此 PR'
      return
    }
    this.leaveThreadTools()
    this.openWorkspace(projectId)
    if (this.screen!=='workspace') return
    this.watchSource=JSON.stringify({projectId:projectId,number:item.number,repository:item.repository,host:item.host})
    this.screen='git'
  }
  closeWorkspace(): void {
    this.watchSource=''
    this.previewBack=undefined
    this.linkedPreviewUrl=''
    this.workspaceBack = undefined
    this.linkedDocument = ''
    this.workspaceProject = undefined
    if (this.screen === 'usage' && this.settingsPage === 'usage') { this.screen = 'settings'; return }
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
    this.workflowReturnThread = id && !this.workflowThreadOrigin ? this.current : ''
    this.workflowHistory = []
    this.selectWorkflow(id)
    this.watchWorkflows()
  }
  leaveWorkflows(): void {
    this.stopWorkflow?.()
    this.stopWorkflow = undefined
    this.workflowGeneration++
    this.workflowList = undefined
    this.workflowRun = undefined
    if (this.settingsPage === 'tasks') { this.screen = 'settings'; return }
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
  workflowBack(): void {
    if (this.workflowSaving) return
    if (this.workflowStepName) { this.workflowStepName = ''; return }
    if (this.workflowHistory.length) {
      const previous=this.workflowHistory[this.workflowHistory.length-1]
      this.workflowHistory=this.workflowHistory.slice(0,-1)
      this.selectWorkflow(previous)
      return
    }
    if (this.workflowId && !this.workflowReturnThread) { this.selectWorkflow(''); return }
    const id=this.workflowReturnThread
    this.workflowReturnThread=''
    this.leaveWorkflows()
    if (id && id !== this.current) this.open(id)
  }

  followRun(id:string):void {
    if (this.workflowId && id && id !== this.workflowId) {
      this.workflowHistory=this.workflowHistory.concat(this.workflowId)
      this.selectWorkflow(id)
    }
  }

  selectWorkflow(id: string): void {
    this.workflowStepName=''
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
    if (this.pending || this.taskCloneStatus || !this.newProjectId || this.offline) return
    const model = this.models()[this.selectedModel]
    if (!model || !this.projects.some((p: Project) => p.id === this.newProjectId)) return
    this.pending = true
    const id = util.generateRandomUUID()
    const projectId = this.newProjectId
    try {
      const command = createThread(id,util.generateRandomUUID(),projectId,this.title.trim() || '新会话',model)
      if (this.taskDraft.worktree || this.taskDraft.branch || this.taskDraft.model || this.taskDraft.mode || this.taskDraft.interaction) {
        await taskWrite(this.session,'orchestration.launchThread',taskLaunch(command,this.taskDraft))
      } else {
        await dispatch(this.session,command)
      }
      if (this.taskPhoto) this.photos.set(id,this.taskPhoto)
      this.clearTask()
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
      if (this.draft && !this.heldSend) {
        MenuItem({content:'清空草稿'}).onClick(() => this.confirmClearDraft())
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
    this.measureDraft()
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
    this.measureDraft()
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
      if (accepted) {
        prefs.deleteSync(draftKey)
        if (record.appliesModel) prefs.deleteSync('model:' + draftKey)
      }
      prefs.deleteSync(key)
      await prefs.flush()
    }
    catch (e) {
      prefs.putSync(key,JSON.stringify(record))
      if (accepted) {
        prefs.putSync(draftKey,draft)
        if (record.appliesModel && this.nextModel) prefs.putSync('model:' + draftKey,JSON.stringify(this.nextModel))
      }
      throw new Error('Studio 结果已取得，但手机无法保存回执，请刷新')
    }
    if (this.session.workspaceKey === record.workspaceKey && this.current === record.threadId) {
      if (accepted && record.appliesModel) this.nextModel = undefined
      this.heldSend = false
    }
  }
  acceptedSend(threadId: string): void {
    this.photos.delete(threadId)
    this.showAttachment(undefined)
    this.drafts.delete(threadId)
    this.draft = ''
    this.measureDraft()
    this.expandedActivity = ''
    this.expandedTool = ''
    this.expandedMessage = ''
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
  rememberOfflineThread(thread: Thread): void {
    const cached: Thread = {
      id:thread.id, title:thread.title, projectId:thread.projectId, status:thread.status, updatedAt:thread.updatedAt,
      modelSelection:thread.modelSelection, runtimeMode:thread.runtimeMode, interactionMode:thread.interactionMode,
      lineage:thread.lineage
    }
    try {
      this.prefs?.putSync('cached:' + this.draftKey(thread.id),JSON.stringify(cached))
      this.prefs?.flush().catch(() => {})
    } catch (e) {}
  }

  restoreOfflineThread(): void {
    if (!this.current || !this.session.environmentId) return
    try {
      const raw = this.prefs?.getSync('cached:' + this.draftKey(this.current),'') as string
      if (!raw) return
      const cached = JSON.parse(raw) as Thread
      if (cached.id === this.current && cached.modelSelection) this.threads = [cached]
    } catch (e) {}
  }

  readOutbox(id: string): OfflineEntry[] {
    if (!id || !this.session.workspaceKey) return []
    try {
      const raw = this.prefs?.getSync('outbox:' + this.draftKey(id),'[]') as string
      return JSON.parse(raw) as OfflineEntry[]
    } catch (e) { return [] }
  }

  async saveOutbox(next: OfflineEntry[], consumeDraft: boolean = false): Promise<void> {
    const prefs = this.prefs
    if (!prefs) throw new Error('无法保存离线队列')
    const draftKey = this.draftKey(this.current)
    const key = 'outbox:' + draftKey
    const previous = this.outbox
    try {
      if (next.length) prefs.putSync(key,JSON.stringify(next))
      else prefs.deleteSync(key)
      if (consumeDraft) {
        prefs.deleteSync(draftKey)
        prefs.deleteSync('model:' + draftKey)
      }
      await prefs.flush()
      this.outbox = next
    } catch (e) {
      prefs.putSync(key,JSON.stringify(previous))
      if (consumeDraft) {
        prefs.putSync(draftKey,this.draft)
        if (this.nextModel) prefs.putSync('model:' + draftKey,JSON.stringify(this.nextModel))
      }
      throw new Error('无法保存离线队列')
    }
  }

  removeOfflineFile(row: OfflineEntry): void {
    if (row.attachment) removeQueuedAttachment(this.getUIContext().getHostContext() as common.UIAbilityContext,row.command.commandId)
  }

  async enqueueOffline(): Promise<void> {
    const thread = this.thread()
    const workspaceKey = this.session.workspaceKey
    const environmentId = this.session.environmentId
    if (!thread || !workspaceKey || !environmentId || this.pending || this.heldSend || this.draining ||
        this.dictating || !this.draft.trim()) return
    const id = util.generateRandomUUID()
    const command = queueText(thread.id,id,util.generateRandomUUID(),this.draft)
    command.modelSelection = this.composerModel()
    const photo = this.photos.get(thread.id)
    const item: OfflineEntry = {
      command,workspaceKey,environmentId,projectId:thread.projectId,runtimeMode:thread.runtimeMode,
      interactionMode:thread.interactionMode,attachment:photo?.info
    }
    this.pending = true
    try {
      if (photo) await storeQueuedAttachment(this.getUIContext().getHostContext() as common.UIAbilityContext,id,photo.bytes)
      await this.saveOutbox(this.outbox.concat([item]),true)
      this.drafts.delete(thread.id)
      this.draft = ''
      this.measureDraft()
      this.nextModel = undefined
      this.photos.delete(thread.id)
      this.showAttachment(undefined)
      this.feedback = '已保存在手机，重连后按顺序发送'
    } catch (e) {
      this.removeOfflineFile(item)
      this.feedback = (e as Error).message
    } finally {
      this.pending = false
      if (!this.offline) this.sync()
    }
  }

  async cancelOffline(row: OfflineEntry): Promise<void> {
    if (this.pending || this.draining || row.attempted) return
    this.pending = true
    try {
      await this.saveOutbox(this.outbox.filter(item => item.command.commandId !== row.command.commandId))
      this.removeOfflineFile(row)
    } catch (e) { this.feedback = (e as Error).message }
    finally { this.pending = false }
  }

  async reconcileOutbox(ids: string[]): Promise<void> {
    if (!this.outbox.length || this.draining || this.pending) return
    const confirmed = this.outbox.filter(row => ids.includes(row.command.messageId || ''))
    if (!confirmed.length) return
    await this.saveOutbox(this.outbox.filter(row => !confirmed.includes(row)))
    confirmed.forEach(row => this.removeOfflineFile(row))
  }

  async drainOutbox(thread: Thread): Promise<void> {
    const row = this.outbox[0]
    if (!row || row.attempted || row.error || this.draining || this.pending ||
      this.offline || !this.active || !this.loaded || rank(thread) === 0) return
    const session = this.session
    if (!offlineMatches(row,session.workspaceKey || '',session.environmentId || '',thread)) {
      this.feedback = '会话或权限已改变，离线消息暂停'
      return
    }
    this.draining = true
    this.pending = true
    try {
      if (row.attachment && !row.command.attachments?.length) {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext
        const data = await readQueuedAttachment(context,row.command.commandId,row.attachment.sizeBytes)
        row.command.attachments = [await uploadPhoto(session,row.attachment,data)]
      }
      if (this.session !== session || this.current !== thread.id || !this.active) return
      const fresh = this.thread()
      if (!fresh || !offlineMatches(row,session.workspaceKey || '',session.environmentId || '',fresh) ||
          fresh.activeRunId !== thread.activeRunId || this.offline) return
      if (!busy(thread) && !this.queued.length) {
        row.command.dispatchMode = {type:'start_immediately'}
        row.command.explicitQueue = undefined
      }
      row.attempted = true
      await this.saveOutbox(this.outbox.slice())
      if (!this.active || this.session !== session || this.current !== thread.id) {
        row.attempted = false
        await this.saveOutbox(this.outbox.slice())
        return
      }
      await dispatch(session,row.command)
      await this.saveOutbox(this.outbox.slice(1))
      this.removeOfflineFile(row)
      this.feedback = 'Studio 已收到离线消息'
    } catch (e) {
      if (e instanceof CommandRejected) {
        row.attempted = false
        row.error = (e as Error).message
        await this.saveOutbox(this.outbox.slice()).catch(() => {})
      }
      this.feedback = row.attempted ? '离线消息回执待核对，正在检查会话记录' : (e as Error).message
    } finally {
      this.draining = false
      this.pending = false
      if (this.active && this.session === session && this.current === thread.id && this.outbox[0] !== row) {
        this.sync()
      }
    }
  }

  async send(queue: boolean = false): Promise<void> {
    if (this.spectator) { this.feedback='这是只读会话，当前连接不允许发送'; return }
    if (this.offline || this.outbox.length) {
      await this.enqueueOffline()
      return
    }
    const t = this.thread()
    const session = this.session
    const workspaceKey = session.workspaceKey
    const prefs = this.prefs
    if (!t || !this.canSend() || !workspaceKey || !prefs || (queue && !t.activeRunId)) return
    if (t.activeRunId && !queue && !this.canSteer()) return
    this.pending = true
    this.feedback = ''
    this.getUIContext().getFocusController().clearFocus()
    const messageId = util.generateRandomUUID()
    const commandId = util.generateRandomUUID()
    const cmd = queue ? queueText(t.id,commandId,messageId,this.draft) :
      sendText(t.id,commandId,messageId,this.draft,t.activeRunId || '')
    const steer = cmd.dispatchMode?.type === 'steer_active'
    cmd.modelSelection = modelForSend(t.modelSelection,this.nextModel,steer)
    const record: PendingSend = {
      workspaceKey, threadId:t.id, commandId:cmd.commandId, messageId, appliesModel:!!this.nextModel && !steer
    }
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
      const shell = await fetchShell(session,t.id)
      const latest = shell.threads.find((row: Thread) => row.id === t.id && row.projectId === t.projectId)
      if (session !== this.session || this.current !== t.id || !this.active ||
          !acceptSnapshot(this.shellVersion,shell) || !latest || latest.archivedAt || latest.deletedAt ||
          latest.pendingRuntimeRequest || (latest.activeRunId || '') !== (t.activeRunId || '') ||
          (!latest.activeRunId && busy(latest)) ||
          (!steer && JSON.stringify(latest.modelSelection) !== JSON.stringify(t.modelSelection))) {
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
    return !!t && !!this.prefs && !this.pending && !this.heldSend && !this.offline && this.loaded && !this.plannedPermission &&
      !!this.draft.trim() && rank(t) !== 0 && (!busy(t) || !!t.activeRunId)
  }

  startNew(): void {
    this.clearTask()
    this.taskPicker = false
    this.authError=''
    this.newProjectId = this.filterId || this.thread()?.projectId ||
      (this.projects.length === 1 ? this.projects[0].id : '')
    this.getUIContext().getFocusController().clearFocus()
    this.selectedModel = 0
    this.addMode = this.projects.length ? 'thread' : 'project'
    if (this.addMode === 'project') this.loadTaskSources()
    this.feedback = ''
    this.creating = true
  }

  closeNew(): void {
    this.clearTask()
    this.taskPicker = false
    this.getUIContext().getFocusController().clearFocus()
    this.creating = false
    this.feedback = ''
  }
  beginStudioRoute(origin: string,id: string): void {
    if (this.pending || this.busyAuth || !id || !origin) return
    this.beginPairUpdate()
    this.desiredStudioOrigin = origin
    this.desiredStudioId = id
    this.authError = '请提供此地址新签发的配对链接 · ' + origin
  }
  beginPairUpdate(): void {
    this.desiredStudioOrigin = ''
    this.desiredStudioId = ''
    this.updatingPair = true
    this.link = ''; this.authError = ''
    this.epoch++; clearTimeout(this.timer)
    this.closeStreams()
    this.screen = 'pair'
  }
  cancelPairUpdate(): void {
    this.desiredStudioOrigin = ''
    this.desiredStudioId = ''
    this.updatingPair = false
    this.linkFromStudios=false
    this.link = ''; this.authError = ''
    if (!this.creating && (this.settingsPage === 'environments' ||
      this.settingsPage.startsWith('environments/detail'))) { this.screen = 'settings'; this.sync(); return }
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
      this.selectTaskProject(project.id)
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
      .width(48).height(48).padding(0).borderRadius(12).fontSize(23)
      .backgroundColor(Color.Transparent).fontColor(ink).accessibilityText(name)
      .enabled(enabled).onClick(action)
  }

  @Builder
  connectView() {
    Scroll() {
      Column({ space: 16 }) {
        PairWelcome({adding:this.linkFromStudios,updating:this.updatingPair,busy:this.busyAuth,error:this.authError,
          onEdit:() => { this.authError='' },
          onSubmitLink:(link:string) => {
            if (this.screen !== 'pair' || this.busyAuth) return
            this.link=link
            this.pair()
          },
          onCancel:() => { this.cancelPairUpdate() }})
        this.savedStudioLinks()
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

  closeSettings(): void {
    this.settingsPage = ''
    this.screen = 'desk'
    this.sync()
  }

  async openLegal(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      await context.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: 'https://t3.codes/legal'
      })
    } catch (e) {
      this.feedback = '无法打开浏览器，请稍后重试'
    }
  }

  @Builder
  settingsContent(section: string) {
    if (section === 'threads') {
      Text('默认模型').fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
      Button(this.defaultModel ? this.defaultModel + ' ▾' : '自动（跟随项目） ▾')
        .height(43).width('100%').backgroundColor(fill).fontColor(accent).bindMenu(this.defaultMenu())
      Text('只用于从这台手机创建的新会话，也可以在创建前临时换模型。')
        .fontSize(12).fontColor(grey).lineHeight(18)
    } else if (section === 'appearance') {
      Text('外观与布局').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey).margin({ top: 10 })
      Row({ space: 5 }) {
        this.appearanceOption('跟随系统', 0)
        this.appearanceOption('浅色', 1)
        this.appearanceOption('深色', 2)
      }.width('100%')
      Text('分栏宽度  ' + Math.round(this.defaultPaneWidth()) + ' vp').fontSize(15).fontColor(ink)
      Button('按屏宽自动调整').height(38).fontColor(accent).backgroundColor(fill)
        .onClick(() => { this.sidebarWidth = 0; this.saveSettings() })
      Slider({ value: this.defaultPaneWidth(), min: 220, max: 460, step: 4 })
        .width('100%').selectedColor(accent)
        .onChange((value: number, mode: SliderChangeMode) => {
          this.sidebarWidth = value
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) this.saveSettings()
        })
    } else if (section === 'keyboard') {
      this.settingLink('系统输入法', '打开手机设置，查看或更换当前键盘', () => this.chooseKeyboard())
    } else if (section === 'notifications') {
      this.settingLink(this.reminders ? '关闭本机工作提醒' : '开启本机工作提醒',
        '应用在前台同步到待办或结果时提醒。关闭应用后不会接收新任务通知。', () => this.toggleReminders())
      this.settingLink('系统通知权限',this.notificationBlocked?'未开启 · 前往系统设置':'检查横幅、锁屏提醒与声音',() => this.manageReminders())
      Text('云推送').fontSize(15).fontColor(ink).width('100%')
      Text('当前直连 Studio。上游推送服务只接受 iOS 和 Android 注册，暂不支持鸿蒙推送。')
        .fontSize(13).fontColor(grey).width('100%')
    } else if (section === 'providers') {
      Text('Studio').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey).margin({ top: 8 })
      this.settingLink('刷新 Studio 模型与命令',this.catalogError || '读取已连接 Studio 的目录',() => this.loadCatalog())
      ForEach(this.studioProviders,(provider: ProviderCatalog) => {
        Text((provider.displayName || provider.instanceId) + ' · ' + provider.status)
          .fontSize(13).fontColor(grey).width('100%')
      },(provider: ProviderCatalog) => provider.instanceId + provider.status)
    } else if (section === 'usage') {
      if (!this.offline && !this.pending) {
        this.settingLink('用量与限额', '按模型查看用量和预估费用', () => this.openUsage())
      } else {
        Text(this.offline || '正在处理请求，请稍后再试').fontColor(grey)
      }
    } else if (section === 'tools') {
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
    } else if (section === 'permissions') {
      PermissionTable({session:this.session,title:this.environment?.label || 'Studio'})
    } else if (section === 'diagnostics') {
      Column({ space: 6 }) {
        Text('Mac Studio').fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
        if (this.environment) {
          Text((this.environment.label || 'Studio') + ' · ' + (this.environment.serverVersion || '版本未知') +
            ' · 协议 ' + this.environment.orchestrationProtocolVersion).fontSize(13).fontColor(grey)
        }
        Text(this.offline || this.origin).fontSize(13).fontColor(grey).copyOption(CopyOptions.InApp)
      }.width('100%').alignItems(HorizontalAlign.Start).padding(13).backgroundColor(fill).borderRadius(12)
    } else if (section === 'environments') {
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
    } else if (section === 'about') {
      Text('T3 Pocket 0.1.8').fontSize(12).fontColor(grey)
    } else if (section === 'tasks') {
      this.settingLink('查看工作流运行', '搜索运行、查看步骤和处理需要回答的问题', () => this.enterWorkflows())
    } else if (section === 'archive') {
      this.settingLink('查看归档会话', '查看或恢复当前 Studio 的归档会话', () => this.openArchive())
    } else if (section === 'legal') {
      this.settingLink('T3 Code 法律信息', '在浏览器中打开 t3.codes/legal', () => this.openLegal())
    }
    if (this.authError || this.feedback) { Text(this.authError || this.feedback).fontColor(amber) }
  }

  @Builder
  settingsView() {
    SettingsPanel({
      onStudiosChanged:() => { this.listStudios() },
      onChooseStudio:(key: string) => { this.switchStudio(key) },
      onPairStudio:(url: string,id: string) => { this.beginStudioRoute(url,id) },
      onLanguage:(locale: string) => { this.uiLocale = locale },
      onTaskBack:(action?: () => void) => { this.settingsTaskBack = action },
      session:this.session, environment:this.environment, projects:this.projects, threads:this.threads,
      online:!this.offline, retryConnection:() => { this.sync() },
      projectGrouping:this.projectGrouping, onGrouping:(mode: string) => { this.projectGrouping = mode },
      page: $settingsPage, grouped: $grouped, rowHeight: $rowHeight,
      sendOnEnter: $sendOnEnter, openAtLast: $openAtLast, followUpMode: $followUpMode, showDiffFiles: $showDiffFiles,
      wrapTitles: $wrapTitles, navigationConfig: $navigationConfig, prefs: this.prefs,
      content: (section: string) => { this.settingsContent(section) },
      save: () => { this.saveSettings() },
      close: () => { this.closeSettings() }
    })
  }

  filterScopeName(): string {
    const current = activeProjectScope(this.projects,this.projectGrouping,this.filterId)
    return current ? scopeName(current) : this.filterId ? this.projectName(this.filterId) : '全部项目'
  }

  @Builder
  projectMenu(isNew: boolean) {
    Menu() {
      if (!isNew) {
        MenuItem({ content: '全部项目' }).selected(!this.filterId).onClick(() => { this.filterId = '' })
        ForEach(projectScopes(this.projects,this.projectGrouping), (group: ProjectScope) => {
          MenuItem({content:scopeName(group)}).selected(group.members.includes(this.filterId))
            .onClick(() => { this.filterId = group.id })
        }, (group: ProjectScope) => group.id + ':' + scopeName(group) + ':' + group.members.join(','))
      } else {
        ForEach(this.projects, (p: Project) => {
          MenuItem({ content: p.title }).selected(this.newProjectId === p.id)
            .onClick(() => {
              this.newProjectId = p.id
              this.selectedModel = 0
              this.feedback = ''
            })
        }, (p: Project) => p.id + p.title)
      }
    }
  }

  // Android WorkspaceListHeader uses a single overflow menu. The horizontal
  // ThreadListFilters chip row belongs to the other header implementation.
  @Builder
  threadFilterMenu() {
    Menu() {
      MenuItem({content:'项目范围',labelInfo:this.filterScopeName(),
        builder:this.projectMenu(false)})
      MenuItemGroup({header:'会话状态'}) {
        MenuItem({content:'全部'}).selected(this.listScope === 0).onClick(() => { this.listScope = 0 })
        MenuItem({content:'运行中'}).selected(this.listScope === 2).onClick(() => { this.listScope = 2 })
        MenuItem({content:'待处理'}).selected(this.listScope === 1).onClick(() => { this.listScope = 1 })
      }
      if (this.filterId || this.listScope) {
        MenuItem({content:'清除筛选'}).onClick(() => { this.filterId = ''; this.listScope = 0 })
      }
      MenuItemGroup({header:'工作区'}) {
        MenuItem({content:'归档'}).onClick(() => this.openArchive())
        MenuItem({content:'工作流'}).onClick(() => this.enterWorkflows())
        MenuItem({content:'项目'}).onClick(() => this.openProjectTab('files'))
      }
    }
  }

  diffVisible(key: string): boolean {
    return this.showDiffFiles ? this.hiddenDiff !== key : this.expandedDiff === key
  }

  toggleDiff(key: string): void {
    if (this.showDiffFiles) this.hiddenDiff = this.hiddenDiff === key ? '' : key
    else this.expandedDiff = this.expandedDiff === key ? '' : key
  }

  @Builder
  statusDot(t: Thread) {
    Row().width(8).height(8).borderRadius(4)
      .backgroundColor(t.status === 'failed' ? failureColor : rank(t) === 0 ? amber : rank(t) === 1 ? runColor : grey)
      .opacity(rank(t) < 2 || t.status === 'failed' ? 1 : 0.36)
      .accessibilityText(label(t))
  }

  @Builder
  item(t: Thread) {
    Row({ space: 10 }) {
      if (this.selectedIds.length) {
        Text(this.selectedIds.includes(t.id) ? '☑' : '☐').fontColor(accent).fontSize(20)
      } else { this.statusDot(t) }
      Column({ space: 4 }) {
        Text(t.title).fontSize(16).fontWeight(t.id === this.mainId() ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(ink).maxLines(this.wrapTitles ? 2 : 1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        if (this.search.trim() && this.snippet(t)) {
          Text(this.snippet(t)).fontSize(12).fontColor(grey).maxLines(1)
            .textOverflow({overflow:TextOverflow.Ellipsis}).width('100%')
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (t.pinnedAt) Text('置顶').fontSize(11).fontColor(accent)
      if (rank(t) !== 2) {
        Text(label(t,this.connectionPhase())).fontSize(11).fontColor(rank(t) === 1 ? accent : amber)
          .maxLines(1).constraintSize({maxWidth:84}).textOverflow({overflow:TextOverflow.Ellipsis})
      } else {
        Text(timeLabel(t.updatedAt)).fontSize(11).fontColor(grey)
      }
    }.width('100%').constraintSize({ minHeight: this.rowHeight || 48 }).padding({ left: 10, right: 9, top: 8, bottom: 8 })
      .backgroundColor(t.id === this.mainId() ? selected : Color.Transparent).borderRadius(15)
      .enabled(!this.pending).id('session-row:' + t.id).onClick(() => this.chooseRow(t))
      .bindContextMenu(this.listActions([t.id]),ResponseType.LongPress)
  }

  @Builder
  section(title: string) {
    Text(title).width('100%').height(34).padding({ left: 10 }).fontSize(12).fontWeight(FontWeight.Medium)
      .fontColor(grey).textAlign(TextAlign.Start)
  }

  localizedNav(label: string): string {
    let key: string = ''
    if (label === '聊天') key = 'nav-chat'
    else if (label === '问题') key = 'nav-issues'
    else if (label === 'PR') key = 'nav-pr'
    else if (label === '用量') key = 'nav-usage'
    else if (label !== '设置') return label
    return languageLabel(this.uiLocale,key,label)
  }

  @Builder
  destination(label: string, path: string, action: () => void, enabled: boolean = true) {
    Flex({direction:this.railExpanded ? FlexDirection.Row : FlexDirection.Column,alignItems:ItemAlign.Center,
      justifyContent:this.railExpanded ? FlexAlign.Start : FlexAlign.Center}) {
      Shape() {
        Path({commands:path}).fill(Color.Transparent).stroke(ink)
          .strokeWidth(this.getUIContext().px2vp(1.9)).strokeLineJoin(LineJoinStyle.Round).strokeLineCap(LineCapStyle.Round)
      }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(24),height:this.getUIContext().px2vp(24)})
        .width(24).height(24)
      if (!this.wide || this.railExpanded) Text(this.localizedNav(label)).fontSize(this.railExpanded ? 14 : 12).margin({left:this.railExpanded ? 12 : 0}).fontColor(ink)
    }.height(this.wide ? 48 : 58).margin({bottom:this.wide ? 4 : 0}).flexGrow(this.wide ? 0 : 1).width(this.wide ? '100%' : 'auto')
      .padding({left:this.railExpanded ? 12 : 0}).borderRadius(this.wide ? 24 : 22)
      .backgroundColor(label === '聊天' ? selected : Color.Transparent)
      .enabled(enabled && !this.pending).id('nav-' + label).accessibilityText(this.localizedNav(label)).onClick(() => {
        this.railExpanded = false
        action()
      })
  }

  @Builder
  navigationSlot(slot: string) {
    if (slot === 'threads') {
      this.destination('聊天','M 3 4 H 21 V 17 H 10 L 5 21 V 17 H 3 Z M 7 9 H 17 M 7 12 H 14', () => {
        if (this.current && !this.sidebarVisible()) this.toggleSidebar()
        this.getUIContext().getFocusController().clearFocus()
        this.listScope = 0
        this.search = ''
      })
    } else if (slot === 'issues') {
      this.destination('问题','M 21 12 A 9 9 0 1 1 3 12 A 9 9 0 1 1 21 12 M 14 12 A 2 2 0 1 1 10 12 A 2 2 0 1 1 14 12',
        () => this.openProjectTab('issues'),!this.offline && this.environment?.capabilities?.issues === true)
    } else if (slot === 'pullRequests') {
      this.destination('PR','M 5 8 V 16 M 5 8 A 2.5 2.5 0 1 1 5.1 8 M 5 16 A 2.5 2.5 0 1 0 5.1 16 M 12 6 H 16 Q 19 6 19 10 V 16 M 15 3 L 12 6 L 15 9 M 19 16 A 2.5 2.5 0 1 0 19.1 16',() => this.openProjectTab('pr'),!this.offline && this.environment?.capabilities?.pullRequests === true)
    } else if (slot === 'usage') {
      this.destination('用量','M 5 19 V 11 H 7 V 19 Z M 11 19 V 4 H 13 V 19 Z M 17 19 V 8 H 19 V 19 Z',() => this.openUsage(),!this.offline)
    }
  }

  @Builder
  navigation() {
    Flex({direction:this.wide ? FlexDirection.Column : FlexDirection.Row,alignItems:ItemAlign.Center}) {
      if (this.wide) {
        Row() { this.icon('☰','导航菜单',() => { this.railExpanded = !this.railExpanded }) }.height(52).width('100%')
        Button(this.railExpanded ? '＋  ' + languageLabel(this.uiLocale,'new-thread','新建会话') : '✎').height(48).width('100%').padding(0).borderRadius(16)
          .fontSize(this.railExpanded ? 15 : 24).backgroundColor(accent).fontColor(onAccent)
          .margin({top:12}).accessibilityText('新建会话或添加项目').enabled(!this.pending && !this.offline)
          .onClick(() => { this.railExpanded = false; this.startNew() })
        Blank()
      }
      ForEach(navigationSlots(this.navigationConfig,this.lastProjectTab,
        this.environment?.capabilities?.pullRequests === true,this.environment?.capabilities?.issues === true),
        (slot: string) => {
          this.navigationSlot(slot)
        }, (slot: string) => JSON.stringify([slot,this.wide,this.railExpanded,!!this.offline,
          this.environment?.capabilities?.pullRequests,this.environment?.capabilities?.issues,this.pending]))
      this.destination('设置','M 10 2 H 14 L 15 5 L 18 4 L 21 7 L 19 10 L 22 11 V 14 L 19 15 L 20 18 L 17 21 L 14 19 L 13 22 H 10 L 9 19 L 6 20 L 3 17 L 5 14 L 2 13 V 10 L 5 9 L 4 6 L 7 3 L 10 5 Z M 16 12 A 4 4 0 1 1 8 12 A 4 4 0 1 1 16 12',
        () => {
          this.getUIContext().getFocusController().clearFocus()
          this.settingsPage = ''
          this.screen = 'settings'
          this.feedback = ''
          this.epoch++
          clearTimeout(this.timer)
          this.closeStreams()
        })
      if (this.wide) { Blank() }
    }.height(this.wide ? '100%' : 76).width(this.wide ? (this.railExpanded ? 240 : 72) : '100%').backgroundColor(fill)
      .padding({top:this.wide ? 4 : 0,left:this.wide ? 12 : 0,right:this.wide ? 12 : 0})
  }

  @Builder
  sidebar() {
    Column({ space: 0 }) {
      Row() {
        if (this.searchingThreads || this.search) {
          this.icon('←','退出搜索',() => { this.search = ''; this.searchingThreads = false })
          Column() {
            SearchField({query:$search, hint:languageLabel(this.uiLocale,'search-title','搜索'), fieldId:'thread-search',focusOnMount:this.searchingThreads})
          }.layoutWeight(1)
        } else {
          Text(this.offline ? '正在重新连接…' : 'T3 Pocket').maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).fontSize(20).fontWeight(FontWeight.Medium).fontColor(ink).layoutWeight(1)
          Button({type:ButtonType.Normal}) {
            Shape() {
              Path({commands:'M 16 16 L 21 21 M 17 10 A 7 7 0 1 1 3 10 A 7 7 0 1 1 17 10'})
                .fill(Color.Transparent).stroke(ink).strokeWidth(this.getUIContext().px2vp(2)).strokeLineCap(LineCapStyle.Round)
            }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(24),height:this.getUIContext().px2vp(24)})
              .width(24).height(24)
          }.width(48).height(48).padding(0).backgroundColor(Color.Transparent)
            .id('thread-search-open').accessibilityText(languageLabel(this.uiLocale,'search-threads','搜索会话')).onClick(() => { this.searchingThreads = true })
        }
        Button({type:ButtonType.Normal}) {
          Shape() {
            Path({commands:'M 3 4 H 21 L 14 12 V 19 L 10 21 V 12 Z'}).fill(this.filterId || this.listScope ? accent : Color.Transparent).stroke(this.filterId || this.listScope ? accent : ink)
              .strokeWidth(this.getUIContext().px2vp(2)).strokeLineJoin(LineJoinStyle.Round)
          }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(24),height:this.getUIContext().px2vp(24)})
            .width(24).height(24)
        }.width(48).height(48).padding(0).backgroundColor(Color.Transparent)
          .id('thread-filter-menu').accessibilityText(this.filterId || this.listScope ? '筛选会话，已启用' : '筛选会话')
          .bindMenu(this.threadFilterMenu())
        if (this.current && this.docked) {
          this.icon('⤢','收起侧栏',() => this.toggleSidebar(),!this.pending)
        }
      }.width('100%').height(56).padding({left:10,right:2}).backgroundColor(fill)
      if (this.selectedIds.length) this.selectionBar()
      if (this.searchNote && this.search) Text(this.searchNote).fontColor(grey).fontSize(12).width('100%').padding(6)
      Stack({alignContent:Alignment.BottomEnd}) {
        if (this.searchingThreads && !this.search.trim() && this.recentSearches.length) {
          this.historyRows()
        } else if (this.rows().length) {
          List() {
            ForEach(this.sidebarBlocks(), (group: SidebarBlock) => {
              if (group.first && group.section !== 'active') {
                ListItem() {
                  this.section(group.section === 'pinned' ? '置顶' : group.section === 'settled' ? '已完成' : '稍后处理')
                }
              }
              if (group.name) {
                ListItem() {
                  Row({space:6}) {
                    Text(group.collapsed ? '›' : '⌄').fontSize(15).fontColor(grey)
                    Text(group.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor(ink)
                      .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
                    Text(String(group.items.length) + (group.partial ? '+' : '')).fontSize(12).fontColor(grey)
                    Button('⋯').width(38).height(40).padding(0).backgroundColor(Color.Transparent).fontColor(ink)
                      .id('edit-thread-group-'+(group.items[0]?.group?.id || group.key))
                      .accessibilityText('分组操作').bindMenu(this.groupActions(group))
                  }.height(60).width('100%').padding({left:8})
                    .onClick(() => this.toggleGroup(group.key))
                }
              }
              ForEach(group.items.filter((t: Thread) => !group.collapsed || t.id === this.current), (t: Thread) => {
                ListItem() {
                  Row() {
                    if (group.name) { Divider().vertical(true).height(48).color(line).margin({left:12,right:5}) }
                    Column() { this.item(t) }.layoutWeight(1)
                  }.width('100%')
                }.swipeAction({start:this.swipeSelect.bind(this,t),end:this.swipeEnd.bind(this,t)})
              }, (t: Thread) => t.id + t.updatedAt + label(t))
            }, (group: SidebarBlock) => JSON.stringify([this.wrapTitles,this.rowHeight,group.section,group.key,group.name,group.first,group.partial,
              group.collapsed,this.current,this.selectedIds,this.search,this.historyHits,group.items.map((item: Thread) => item.id + item.updatedAt + label(item))]))
          }.width('100%').height('100%').scrollBar(BarState.Off).contentEndOffset(76)
            .onDidScroll((offset: number) => {
              this.sidebarScroll += offset
              if (Math.abs(this.sidebarScroll) >= 12) {
                this.fabExpanded = this.sidebarScroll < 0
                this.sidebarScroll = 0
              }
            })
        } else {
          Column({ space: 10 }) {
            Text(this.refreshing && !this.projects.length ? '正在同步会话…' :
              (this.search || this.listScope ? '没有匹配的会话' : '还没有会话'))
              .fontSize(15).fontColor(grey).textAlign(TextAlign.Center)
          }.height('100%').width('100%').justifyContent(FlexAlign.Center)
        }
        if (!this.offline && !this.wide && !this.searchingThreads) {
          Button({type:ButtonType.Normal}) {
            Row({space:8}) {
              Text('✎').fontSize(20).fontColor(onAccent)
              if (this.fabExpanded) Text(languageLabel(this.uiLocale,'new-thread','新建会话')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(onAccent)
            }
          }.height(56).padding({left:16,right:16}).borderRadius(18).margin({bottom:16,right:4})
            .backgroundColor(accent).accessibilityText('新建会话或添加项目')
            .enabled(!this.pending).onClick(() => this.startNew())
        }
      }.layoutWeight(1).width('100%').backgroundColor(paper).borderRadius({topLeft:30,topRight:30})
      if (!this.wide && !this.searchingThreads) this.navigation()
    }.padding({ left: 6, right: 6 }).height('100%').backgroundColor(fill)
      .width(this.wide ? (this.docked ? this.paneWidth() : this.defaultPaneWidth()) : '100%')
      .transition(TransitionEffect.opacity(0).combine(TransitionEffect.translate({x: -14}))
        .animation({duration: 180, curve: Curve.EaseOut}))
  }

  @Builder
  newModelMenu() {
    Menu() {
      ForEach(this.models(), (m: Model, index: number) => {
        MenuItem({ content: m.model + ' · ' + m.instanceId }).selected(this.selectedModel === index)
          .onClick(() => { this.selectedModel = index; this.taskDraft.model=undefined; this.taskDraft.mode=''; this.taskDraft.interaction='' })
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

  resetTaskClone(): void {
    this.stopTaskClone?.()
    this.stopTaskClone=undefined
    this.taskCloneId=''
    this.taskCloneStatus=''
  }

  watchTaskClone(id:string): void {
    this.resetTaskClone()
    this.taskCloneId=id
    this.taskCloneStatus='等待 Studio 返回克隆状态'
    const input: TaskEmpty={}
    this.stopTaskClone=subscribe(this.session,'subscribeProjectClones',input,(value:Object) => {
      if (this.taskCloneId !== id || !Array.isArray(value)) return
      this.taskCloneStatus=cloneProgress(value as TaskProgress[],id)
      if (!this.taskCloneStatus) this.resetTaskClone()
    },() => {
      if (this.taskCloneId === id) this.taskCloneStatus='已断开克隆进度，请刷新核对'
    })
  }

  clearTask(): void {
    this.resetTaskClone()
    this.taskRequest++
    this.taskDraft = new TaskDraft()
    this.taskPhoto = undefined
    this.previewTaskPhoto = false
    this.taskRoot = ''; this.taskScopes = []; this.taskSource = ''
    this.taskName = ''; this.taskRemote = ''; this.taskDestination = ''
  }

  selectTaskProject(id:string): void {
    if (id !== this.newProjectId) {
      this.resetTaskClone()
      this.taskDraft = new TaskDraft()
      this.newProjectId=id; this.selectedModel=0
    }
    this.addMode='thread'
    this.feedback=''
  }

  async loadTaskSources(prefill:string=''): Promise<void> {
    const ticket = ++this.taskRequest
    this.taskRoot=''; this.taskSource=''; this.taskScopes=[]
    this.feedback=''
    try {
      const scopes = await taskPermissions(this.session)
      if (ticket !== this.taskRequest) return
      this.taskScopes=scopes
      if (!canAddProject(scopes,false)) throw new Error('当前连接没有项目创建权限')
      const query: TaskEmpty = {}
      const config = await queryStudio(this.session,'server.getConfig',query) as TaskConfig
      if (ticket!==this.taskRequest) return
      this.taskRoot=config.newProjectsRoot || ''
      if (prefill && this.creating && this.addMode==='project' && !this.taskSource && !this.taskRemote &&
          canAddProject(scopes,true) && repositoryLeaf(prefill)) {
        this.taskRemote=prefill
        this.taskDestination=this.taskRoot || '~/'
        this.taskSource='目标'
      }
    } catch (e) { if (ticket === this.taskRequest) this.feedback=(e as Error).message }
  }

  async resolveTaskRemote(): Promise<void> {
    if (this.pending) return
    this.pending=true
    this.feedback=''
    const value=this.taskRemote.trim()
    try {
      let url=value
      if (/^[a-z0-9_.-]+\/[a-z0-9_.-]+$/i.test(value)) {
        const input:TaskLookup={provider:'github',repository:value}
        const remote=await queryStudio(this.session,'sourceControl.lookupRepository',input) as TaskRemote
        url=remote.url
      }
      if (!repositoryLeaf(url)) throw new Error('请输入完整仓库地址，或 GitHub 的所有者/仓库名')
      this.taskRemote=url
      this.taskDestination=this.taskRoot || this.folderPath || '~/'
      this.taskSource='目标'
    } catch (e) { this.feedback=(e as Error).message }
    finally { this.pending=false }
  }

  async submitTaskProject(): Promise<void> {
    if (this.pending || this.offline || this.addMode !== 'project') return
    this.pending=true
    this.feedback=''
    const clone=this.taskSource === '目标'
    const name=this.taskName.trim()
    try {
      const active=this.session
      const granted=await taskPermissions(active)
      if (active !== this.session || !this.creating || this.addMode !== 'project') return
      if (!canAddProject(granted,clone)) throw new Error('当前连接权限不足')
      let result:TaskCreated
      if (clone) {
        const input=taskClone(util.generateRandomUUID(),this.taskRemote,this.taskDestination,new Date().toISOString())
        result=await taskWrite(this.session,'projectClone.start',input) as TaskCreated
        if (result.projectId !== input.projectId) throw new Error('克隆回执不匹配，请刷新项目列表核对')
      } else {
        if (!newTaskPath(this.taskRoot,name)) throw new Error('请检查名称和项目根目录')
        const create:TaskName={name:name}
        result=await taskWrite(this.session,'projects.createNew',create) as TaskCreated
      }
      const root=result.workspaceRoot || result.cwd
      if (!result.projectId || !root) throw new Error('请刷新列表核对项目是否已添加')
      const project:Project={id:result.projectId,title:clone ? repositoryLeaf(this.taskRemote) : name,workspaceRoot:root}
      if (!this.projects.some((row:Project) => row.id === project.id)) this.projects=this.projects.concat([project])
      this.selectTaskProject(project.id)
      if (clone) this.watchTaskClone(project.id)
      this.taskName=''; this.taskRemote=''; this.taskDestination=''; this.taskSource=''
      this.feedback=clone ? '' : result.commitError ? '项目已创建，初始提交失败' : '项目已创建'
      this.sync()
    } catch (e) { this.feedback=(e as Error).message }
    finally { this.pending=false }
  }

  async pickTaskFile(document:boolean): Promise<void> {
    const session=this.session
    const ticket=this.taskRequest
    try {
      const max=this.environment?.capabilities?.fileAttachments?.maxUploadBytes || 0
      if (document && !max) return
      const ctx=this.getUIContext().getHostContext() as common.UIAbilityContext
      const file=document ? await chooseDocument(ctx,Math.min(max,50*1024*1024)) : await choose()
      if (file && session === this.session && ticket === this.taskRequest && this.creating) this.taskPhoto=file
    } catch (e) { this.feedback='无法读取附件，请重新选择' }
  }

  @Builder
  draftContext() {
    if (this.models()[this.selectedModel]) {
      TaskContext({session:this.session,projectId:this.newProjectId,providers:this.studioProviders,
        cwd:this.projects.find((p:Project) => p.id === this.newProjectId)?.workspaceRoot || '',
        model:this.models()[this.selectedModel],draft:$taskDraft,pending:$pending})
    }
    Button('项目文件').height(44).width('100%').fontColor(accent).backgroundColor(fill).enabled(!this.pending)
      .onClick(() => this.openWorkspace(this.newProjectId))
    if (this.taskPhoto) {
      if (this.previewTaskPhoto) {
        DraftPreview({session:this.session,info:this.taskPhoto.info,uri:this.taskPhoto.uri,
            bytes:()=>this.taskPhoto?.bytes})
        Text(this.taskPhoto.info.name+' · '+this.taskPhoto.info.mimeType+' · '+this.taskPhoto.info.sizeBytes+' B').fontColor(ink)
        Button('返回草稿').height(44).enabled(!this.pending).onClick(() => { this.previewTaskPhoto=false })
      } else {
        Button('预览 · '+this.taskPhoto.info.name).height(44).width('100%').enabled(!this.pending)
          .onClick(() => { this.previewTaskPhoto=true })
      }
      Button('移除附件').height(44).enabled(!this.pending).onClick(() => { this.taskPhoto=undefined; this.previewTaskPhoto=false })
    } else {
      Row({space:8}) {
        Button('添加图片').height(44).layoutWeight(1).enabled(!this.pending).onClick(() => { this.pickTaskFile(false) })
        if (this.environment?.capabilities?.fileAttachments?.maxUploadBytes) {
          Button('添加文件').height(44).layoutWeight(1).enabled(!this.pending).onClick(() => { this.pickTaskFile(true) })
        }
      }.width('100%')
    }
  }

  @Builder
  taskSources() {
    if (this.taskSource) {
      Button('‹  '+(this.taskSource === '目标' ? '更换仓库' : '更换来源')).height(44).enabled(!this.pending)
        .onClick(() => { this.taskSource=this.taskSource === '目标' ? '远端' : ''; this.feedback='' })
    }
    if (!this.taskSource) {
      Text(this.session.origin).fontColor(grey).fontSize(14)
      if (this.taskRoot) {
        Button('新建 Git 项目').width('100%').height(46).enabled(!this.pending)
          .onClick(() => { this.taskSource='新建'; this.feedback='' })
      }
      Button('打开 Studio 文件夹').width('100%').height(46).enabled(!this.pending && canAddProject(this.taskScopes,false))
        .onClick(() => { this.taskSource='本地'; this.browse(this.folderPath || '~/') })
      Button('克隆远端仓库').width('100%').height(46).enabled(!this.pending && canAddProject(this.taskScopes,true))
        .onClick(() => { this.taskSource='远端'; this.feedback='' })
      Button('刷新来源与权限').width('100%').height(44).backgroundColor(fill).fontColor(accent)
        .enabled(!this.pending).onClick(() => { this.feedback=''; this.loadTaskSources() })
    } else if (this.taskSource === '本地') {
      this.folderPicker()
    } else if (this.taskSource === '新建') {
      TextInput({placeholder:'项目名称',text:this.taskName}).maxLength(200).enabled(!this.pending)
        .onChange((value:string) => { this.taskName=value })
      Text(newTaskPath(this.taskRoot,this.taskName) || this.taskRoot).fontColor(grey).fontSize(14)
      Button('创建 Git 项目').width('100%').height(46).enabled(!this.pending && !!newTaskPath(this.taskRoot,this.taskName))
        .onClick(() => { this.submitTaskProject() })
    } else if (this.taskSource === '远端') {
      TextInput({placeholder:'仓库 URL 或 GitHub 的所有者/仓库名',text:this.taskRemote}).enabled(!this.pending)
        .onChange((value:string) => { this.taskRemote=value })
      Button('选择目标目录').width('100%').height(46).enabled(!this.pending && !!this.taskRemote.trim())
        .onClick(() => { this.resolveTaskRemote() })
    } else {
      Text(this.taskRemote).fontColor(ink).fontSize(14)
      TextInput({placeholder:'Studio 上的父目录',text:this.taskDestination}).enabled(!this.pending)
        .onChange((value:string) => { this.taskDestination=value })
      Text(this.taskDestination.replace(/\/+$/,'')+'/'+repositoryLeaf(this.taskRemote)).fontColor(grey).fontSize(14)
      Button('克隆并添加项目').width('100%').height(46).enabled(!this.pending && !!this.taskDestination.trim())
        .onClick(() => { this.submitTaskProject() })
    }
  }

  @Builder
  newView() {
    Column() {
      Row({ space: 6 }) {
        this.icon('‹', '取消新建', () => this.closeNew(), !this.pending)
        Text('新建').fontSize(21).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
        if (this.savedStudios.length) {
          Button('连接').height(44).backgroundColor(fill).fontColor(accent).enabled(!this.pending)
            .onClick(() => { this.taskPicker=true })
        }
      }.width('100%').padding({ left: 8, right: 12, top: 6, bottom: 6 })
      Divider().color(line)
      Scroll() {
        Column({ space: 16 }) {
          if (this.feedback) { Text(this.feedback).fontColor(amber).width('100%').fontSize(14) }
          Row({ space: 6 }) {
            Button(languageLabel(this.uiLocale,'new-thread','新建会话'), { type: ButtonType.Normal }).height(42).layoutWeight(1).borderRadius(10)
              .fontColor(this.addMode === 'thread' ? accent : ink)
              .backgroundColor(this.addMode === 'thread' ? selected : fill).enabled(!this.pending)
              .onClick(() => { this.addMode = 'thread'; this.feedback = '' })
            Button('添加项目', { type: ButtonType.Normal }).height(42).layoutWeight(1).borderRadius(10)
              .fontColor(this.addMode === 'project' ? accent : ink)
              .backgroundColor(this.addMode === 'project' ? selected : fill).enabled(!this.pending)
              .onClick(() => {
                this.addMode = 'project'
                this.feedback = ''
                this.loadTaskSources()
              })
          }.width('100%')
          if (this.addMode === 'project') {
            this.taskSources()
          } else {
            Text('项目').fontSize(13).fontColor(grey).width('100%')
            if (this.projects.length) {
              Button((this.newProjectId ? this.projectName(this.newProjectId) : '选择项目') + ' ▾')
                .height(46).width('100%').backgroundColor(fill).fontColor(ink).enabled(!this.pending)
                .onClick(() => { this.taskPicker = true })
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
              this.draftContext()
            }
            if (this.taskCloneStatus) {
              Text(this.taskCloneStatus).fontColor(grey).fontSize(14)
              Button('刷新克隆状态').enabled(!this.pending).height(44).onClick(() => { this.watchTaskClone(this.taskCloneId) })
            }
            Button(this.pending ? '创建中…' : '创建会话').height(46).width('100%')
              .backgroundColor(accent).fontColor(onAccent)
              .enabled(!this.taskCloneStatus && !this.pending && !this.offline && !!this.newProjectId).onClick(() => this.addChat())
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
          this.workflowBack()
        }, !this.workflowSaving)
        Text(this.workflowStepName || (this.workflowId ? '运行详情' : '工作流')).fontSize(22).fontWeight(FontWeight.Bold)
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
            if (this.workflowStepName && this.workflowRun) {
              this.workflowDetails()
            } else if (this.workflowRun) this.workflowRunView()
            else if (!this.workflowError) Text('正在读取运行…').fontColor(grey)
          } else if (this.workflowList) {
            SearchField({query:$workflowSearch, hint:'搜索工作流运行', fieldId:'workflow-search'})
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
          .enabled(!this.workflowSaving).onClick(() => this.followRun(this.workflowRun!.run.parentRunId || ''))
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
      Text('运行步骤').fontSize(16).fontColor(ink).fontWeight(FontWeight.Medium)
      ForEach(workflowClusters(this.workflowRun!),(group:StepCluster) => {
        if (group.names.length>1 && group.kind==='quick') {
          Button(group.names.length+' 个快速步骤').height(42).fontColor(accent).backgroundColor(fill)
            .enabled(!this.workflowSaving).onClick(() => { this.workflowStepName=group.names[0] })
        } else {
          if (group.kind==='together') Text('并行 · '+group.names.length+' 个步骤').fontColor(grey).fontSize(13)
      ForEach(this.workflowRun!.steps.filter((row:WorkflowStep) => group.names.includes(row.name)),(step:WorkflowStep) => {
        Row({space:10}) {
          Text(step.status==='completed' ? '✓' : step.status==='failed' ? '!' : '○').fontColor(accent).width(25)
          Column({space:4}) {
            Text(step.name).fontSize(16).fontColor(ink)
            Text(workflowLabel(step.status)+' · '+workflowLabel(step.kind)+' · '+step.attempts+' 次').fontColor(grey).fontSize(13)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text('›').fontColor(grey).fontSize(22)
        }.width('100%').padding(12).backgroundColor(fill).borderRadius(12)
          .id('workflow-step-'+step.name).enabled(!this.workflowSaving).onClick(() => {this.workflowStepName=step.name})
      },(step:WorkflowStep) => JSON.stringify(step))
        }
      },(group:StepCluster) => JSON.stringify([group,this.workflowRun!.steps.filter((it:WorkflowStep) => group.names.includes(it.name))]))
      ForEach(this.workflowRun!.children ?? [],(child: WorkflowRun) => {
        this.settingLink(child.title || child.workflow,workflowLabel(child.status),() => this.followRun(child.runId))
      },(child: WorkflowRun) => JSON.stringify(child))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  detailSteps(): WorkflowStep[] {
    if (!this.workflowRun) return []
    const group=workflowClusters(this.workflowRun).find((item:StepCluster) =>
      item.kind==='quick' && item.names.includes(this.workflowStepName))
    return this.workflowRun.steps.filter((item:WorkflowStep) => group ? group.names.includes(item.name) : item.name===this.workflowStepName)
  }

  @Builder
  workflowDetails() {
    Column({space:12}) {
      ForEach(this.detailSteps(),(step: WorkflowStep) => {
        Column({ space:4 }) {
          Text(step.name).fontWeight(FontWeight.Medium).fontColor(ink)
          Text(workflowLabel(step.kind) + ' · ' + workflowLabel(step.status) + ' · 尝试 ' + step.attempts +
            (step.ahead === undefined ? '' : ' · 前面 ' + step.ahead)).fontColor(grey).fontSize(13)
          if (step.detail) Text(step.detail).fontColor(grey).fontSize(13)
          if (step.said) Text(step.said).fontColor(ink).copyOption(CopyOptions.LocalDevice)
          if (this.workflowResult(step.result)) {
            Text(this.workflowResult(step.result)).fontColor(ink).copyOption(CopyOptions.LocalDevice)
          }
          if (step.threadId && (!step.environmentId || step.environmentId === this.session.environmentId) && this.threads.some((thread: Thread) => thread.id === step.threadId && !thread.archivedAt)) {
            Button('查看会话').height(36).fontColor(accent).backgroundColor(selected).enabled(!this.workflowSaving)
              .onClick(() => { const origin = this.workflowId
                this.settingsPage = ''
                this.leaveWorkflows()
                this.open(step.threadId || '')
                this.workflowThreadStep=step.threadId || ''
                this.workflowThreadOrigin=origin })
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(fill).borderRadius(10)
      },(step: WorkflowStep) => JSON.stringify(step))
      ForEach((this.workflowRun!.children || []).filter((child:WorkflowRun) => child.parentStep===this.workflowStepName),
        (child:WorkflowRun) => {
          this.settingLink(child.title || child.workflow,workflowLabel(child.status),() => this.followRun(child.runId))
        },(child:WorkflowRun) => JSON.stringify(child))
      if (!this.workflowRun!.steps.some((row:WorkflowStep) => row.name===this.workflowStepName)) {
        Text('这个步骤已不在当前运行中').fontColor(grey)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  copyCode(text: string, message: string = '已复制代码'): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,text)
      pasteboard.getSystemPasteboard().setData(data).then(() => { this.feedback = message })
        .catch(() => { this.feedback = '无法写入剪贴板' })
    } catch (e) { this.feedback = '无法写入剪贴板' }
  }
  confirmLink(address: string): void {
    if (!markdownLink(address)) return
    const local=loopbackLink(address)
    if (local && this.current && this.screen==='desk') {
      this.getUIContext().showAlertDialog({
        title:'打开 Studio 本地服务？',message:local.url,
        primaryButton:{value:'取消',action:()=>{}},
        secondaryButton:{value:'在检查器中打开',action:()=>this.showPreview('local',local.url)}
      })
      return
    }
    this.getUIContext().showAlertDialog({
      title:'打开链接', message:address,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'打开浏览器',action:() => {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext
        context.openLink(address).catch(() => { this.feedback = '无法打开链接' })
      }}
    })
  }

  markdownRoot(): string {
    return this.thread()?.worktreePath || this.projects.find((row: Project) => row.id === this.thread()?.projectId)?.workspaceRoot || ''
  }

  openStudioReference(span: MarkdownSpan): void {
    if (span.kind === 'relative' || span.kind === 'path' || span.kind === 'media' || span.kind === 'embed') {
      const target = documentTarget(this.markdownRoot(),'',span.url || '')
      if (target && target.kind !== 'web') {
        this.openWorkspace(this.thread()?.projectId || '','files',span.url || '')
        return
      }
    }
    const address = span.url || ''
    if (span.kind === 'thread') {
      const id = studioThreadId(address,this.session.environmentId || '')
      if (id && this.threads.some((thread: Thread) => thread.id === id && !thread.archivedAt && !thread.deletedAt)) {
        if (!this.pending) this.open(id)
        return
      }
    }
    this.getUIContext().showAlertDialog({
      title:span.kind === 'path' ? 'Mac 上的文件路径' : '当前列表中找不到此会话',
      message:address,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'复制地址',action:() => this.copyCode(address,'已复制地址')}
    })
  }

  @Builder
  inlineContent(text: string, bold: boolean) {
    this.renderSpans(markdownInline(text),bold)
  }

  @Builder
  renderSpans(spans: MarkdownSpan[], bold: boolean) {
    ForEach(spans, (span: MarkdownSpan) => {
      if (span.kind === 'link' && span.url) {
        Span(span.text).fontColor(linkColor).onClick(() => this.confirmLink(span.url || ''))
      } else if (span.kind === 'path' || span.kind === 'thread' || span.kind === 'relative' || span.kind === 'media' || span.kind === 'embed') {
        Span(span.text).fontColor(span.kind === 'thread' ? threadColor : linkColor)
          .fontWeight(span.kind === 'thread' ? FontWeight.Medium : FontWeight.Normal)
          .onClick(() => this.openStudioReference(span))
      } else if (span.kind === 'code') {
        Span(span.text).fontFamily('monospace').fontSize(13).textBackgroundStyle({color:inlineCode,radius:4})
      } else if (span.kind === 'strike') {
        Span(span.text).decoration({type:TextDecorationType.LineThrough})
      } else {
        Span(span.text)
          .fontStyle(span.kind === 'emphasis' ? FontStyle.Italic : FontStyle.Normal)
          .fontWeight(span.kind === 'strong' || bold ? FontWeight.Bold : FontWeight.Normal)
      }
    })
  }

  @Builder
  markdownBlock(group: MarkdownBlock[]) {
    if (group[0].kind === 'rule') {
      Divider().color(line)
    } else if (group[0].kind === 'code') {
      Column({ space:4 }) {
        Row() {
          Text(group[0].language || '代码').fontSize(12).fontColor(grey).layoutWeight(1)
          Button('复制').height(34).fontSize(12).fontColor(accent).backgroundColor(fill)
            .onClick(() => this.copyCode(group[0].text))
        }.width('100%')
        Scroll() {
          Text(group[0].text || ' ').fontFamily('monospace').fontSize(13).fontColor(ink)
            .copyOption(CopyOptions.LocalDevice)
        }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
      }.width('100%').padding(9).backgroundColor(fill).borderRadius(9)
    } else if (group[0].kind === 'table') {
      Scroll() {
        Column() {
          ForEach(group, (row: MarkdownBlock) => {
            Row({space: 12}) {
              ForEach(row.cells ?? [], (cell: string, index: number) => {
                Text() {
                  this.inlineContent(cell, row.level === 1)
                }.layoutWeight(row.columnWeights?.[index] ?? 1)
                  .fontColor(ink).fontSize(14).lineHeight(23)
                  .fontWeight(row.level ? FontWeight.Medium : FontWeight.Normal)
                  .copyOption(CopyOptions.LocalDevice)
              }, (cell: string, index: number) => index + ':' + cell)
            }.alignItems(VerticalAlign.Top).width('100%').padding({top:8,bottom:8})
            Divider().color(line)
          }, (row: MarkdownBlock) => String(row.start))
        }.width('100%').constraintSize({minWidth:(group[0].cells?.length ?? 1) * 112})
      }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
        .margin({top:6,bottom:8})
    } else {
      ForEach(inlineParts(group[0].text),(part: RichPart) => {
        if (part.media) {
          DocumentMedia({session:this.session,threadId:this.current,root:this.markdownRoot(),documentPath:'',href:part.media.url || '',
            label:part.media.text,embedded:part.media.kind === 'embed'})
        } else if (part.spans.length === 1 && (part.spans[0].kind === 'relative' || part.spans[0].kind === 'path')) {
          Text(part.spans[0].text).fontColor(linkColor).fontSize(16).width('100%').constraintSize({minHeight:42})
            .id('thread-document:' + part.spans[0].url)
            .onClick(() => this.openStudioReference(part.spans[0]))
        } else {
          Text() {
            this.renderSpans(part.spans,group[0].kind === 'heading')
          }.fontColor(group[0].kind === 'quote' ? grey : ink)
            .fontSize(group[0].kind === 'heading' ? Math.max(16,21 - group[0].level) : 16)
            .padding({left:group[0].kind === 'list' ? 12 * group[0].level : group[0].kind === 'quote' ? 12 : 0})
            .lineHeight(group[0].kind === 'heading' ? 26 : 23)
            .constraintSize({maxWidth:'100%'}).wordBreak(WordBreak.BREAK_WORD)
            .letterSpacing(0).margin({top:group[0].kind === 'heading' ? 12 : 0,
              bottom:group[0].kind === 'heading' ? 6 : 3}).copyOption(CopyOptions.LocalDevice)
        }
      },(part: RichPart,index: number) => JSON.stringify([this.current,index,part]))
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
      const shell = await fetchShell(session,thread)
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

  toggleActivity(row: TimelineEntry): void {
    this.expandedTool = ''
    if (this.expandedActivity === row.key) {
      this.expandedActivity = ''
      return
    }
    this.expandedActivity = row.key
    if (this.screen !== 'desk') return
    this.newest = false
    // A group at the bottom may have room for its heading only. Keep its details in view.
    setTimeout(() => {
      if (this.screen !== 'desk' || this.expandedActivity !== row.key) return
      const index = this.lines.findIndex((entry: TimelineEntry) => entry.key === row.key)
      if (index >= 0) this.scroll.scrollToIndex(index,false,ScrollAlign.START)
    }, 80)
  }

  @Builder
  workIcon(kind: string) {
    if (kind === 'antigravity') {
      Image($r('app.media.provider_antigravity')).width(17).height(17)
    } else if (kind === 'claude') {
      Image($r('app.media.provider_claude')).width(16).height(16).colorFilter(ink)
    } else if (kind === 'codex') {
      Image($r('app.media.provider_codex')).width(16).height(16).colorFilter(ink)
    } else if (kind === 'terminal') {
      Image($r('app.media.tool_terminal')).width(15).height(15).colorFilter(grey)
    } else if (kind === 'file') {
      Image($r('app.media.tool_file')).width(15).height(15).colorFilter(linkColor)
    } else if (kind === 'browser') {
      Image($r('app.media.tool_browser')).width(15).height(15).colorFilter(linkColor)
    } else if (kind === 'server') {
      Image($r('app.media.tool_server')).width(15).height(15).colorFilter(threadColor)
    } else if (kind === 'agent') {
      Image($r('app.media.tool_agent')).width(15).height(15).colorFilter(grey)
    }
  }

  @Builder
  subagentRow(m: TimelineEntry) {
    Row({space: 8}) {
      this.workIcon(m.icon || 'agent')
      Text(m.toolLabel || this.threads.find((t: Thread) => t.id === m.targetThreadId)?.title || '子会话')
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor(ink).maxLines(1)
        .textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
      if (m.startedAt && (m.completedAt || m.state === 'running')) {
        Text(elapsedLabel(m.startedAt,m.completedAt || '',this.clock)).fontSize(12).fontColor(grey).flexShrink(0)
      }
      Text(itemState(m.state)).fontSize(12).fontColor(m.state === 'running' ? runColor : m.state === 'failed' ? failureColor : grey)
    }.width('100%').constraintSize({minHeight:36}).onClick(() => {
      if (m.targetThreadId) {
        this.open(m.targetThreadId)
      } else if (m.text) {
        this.getUIContext().showAlertDialog({title:m.toolLabel || '子会话',message:m.text,
          primaryButton:{value:'返回',action:() => {}},secondaryButton:{value:'复制',action:() => this.copyCode(m.text,'已复制')}})
      }
    })
  }

  @Builder
  activityView(m: TimelineEntry) {
    Column({space: 5}) {
      Row({space: 7}) {
        this.workIcon(m.activity?.length === 1 ? m.activity[0].icon || '' : 'agent')
        Text(activityLabel(m.activity ?? [])).fontSize(13).fontColor(grey).maxLines(1)
          .textOverflow({overflow:TextOverflow.Ellipsis}).flexShrink(1)
        if (m.settled && m.duration) Text(m.duration).fontSize(12).fontColor(grey)
        Text('›').fontSize(15).fontColor(grey)
          .rotate({ angle: this.expandedActivity === m.key ? 90 : 0 })
          .animation({ duration: 160, curve: Curve.EaseOut })
      }.constraintSize({minHeight:34}).onClick(() => this.toggleActivity(m))
      if (!m.settled && this.expandedActivity !== m.key && latestSummary(m.activity ?? [])) {
        Text() {
          this.inlineContent(latestSummary(m.activity ?? []),false)
        }.fontSize(13).lineHeight(20).fontColor(grey)
          .maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis}).width('100%')
          .onClick(() => this.toggleActivity(m))
      }
      if (this.expandedActivity === m.key) {
        ForEach(m.activity ?? [], (item: TimelineEntry) => {
          Column({space: 4}) {
            if (item.embeddedTool) {
              McpDocument({session:this.session,app:item.embeddedTool,itemId:item.sourceItemId || item.itemId || '',threadId:item.originThread,conversationThreadId:this.current,active:this.active && this.screen==='desk'})
            }
            if (item.type === 'reasoning') {
              Text() {
                this.inlineContent(item.text,false)
              }.fontSize(13).lineHeight(20).fontColor(grey).width('100%').copyOption(CopyOptions.LocalDevice)
            } else if ((m.activity?.length ?? 0) > 1) {
              Row({space: 7}) {
                this.workIcon(item.icon || '')
                Text(activityLabel([item])).fontSize(13).fontColor(item.state === 'failed' ? failureColor : ink)
                  .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).flexShrink(1)
                Text('›').fontSize(15).fontColor(grey)
                  .rotate({ angle: this.expandedTool === item.key ? 90 : 0 })
                  .animation({ duration: 160, curve: Curve.EaseOut })
              }.constraintSize({minHeight:36})
                .onClick(() => { this.expandedTool = this.expandedTool === item.key ? '' : item.key })
            }
            if (item.type !== 'reasoning' && (this.expandedTool === item.key || m.activity?.length === 1)) {
              Text(item.text || itemState(item.state)).fontSize(13).lineHeight(20).fontFamily('monospace')
                .fontColor(ink).copyOption(CopyOptions.LocalDevice).width('100%').padding(10)
                .backgroundColor(fill).borderRadius(8)
              if (item.diff) {
                Button(this.diffVisible(item.key) ? '收起差异' : '查看差异').height(36).fontColor(ink).backgroundColor(fill)
                  .onClick(() => { this.toggleDiff(item.key) })
                if (this.diffVisible(item.key)) {
                  Text(item.diff).fontFamily('monospace').fontSize(13).fontColor(ink).copyOption(CopyOptions.LocalDevice)
                }
              }
            }
          }.alignItems(HorizontalAlign.Start).width('100%')
        }, (item: TimelineEntry) => JSON.stringify(item))
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  measureUserMessage(key: string, height: number): void {
    if (!Number.isFinite(height) || height <= 0) return
    const folded = canFoldBody(height)
    if (folded !== this.longMessages.includes(key)) {
      this.longMessages = folded ? this.longMessages.concat([key]).slice(-500) :
        this.longMessages.filter((id: string) => id !== key)
    }
    if (!this.measuredMessages.includes(key)) this.measuredMessages = this.measuredMessages.concat([key]).slice(-500)
  }

  async shareReply(text: string): Promise<void> {
    if (!text.trim()) return
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      const data = new systemShare.SharedData({utd:uniformTypeDescriptor.UniformDataType.PLAIN_TEXT,content:text})
      const controller = new systemShare.ShareController(data)
      await controller.show(context,{selectionMode:systemShare.SelectionMode.SINGLE,
        previewMode:systemShare.SharePreviewMode.DEFAULT})
    } catch (e) { this.feedback = '系统分享面板未能打开' }
  }

  @Builder
  formattedMessage(m: TimelineEntry) {
    Column() {
      ForEach(displayBlocks(m.text), (group: MarkdownBlock[]) => {
        this.markdownBlock(group)
      }, (group: MarkdownBlock[]) => JSON.stringify(group))
    }.constraintSize({maxWidth:'100%'}).alignItems(HorizontalAlign.Start)
      .onAreaChange((old: Area, current: Area) => {
        if (m.type === 'user_message') this.measureUserMessage(m.key,Number(current.height))
      })
  }

  @Builder
  sentMessage(m: TimelineEntry) {
    Column({space: 0}) {
      if (this.expandedMessage === m.key) {
        this.formattedMessage(m)
      } else {
        Scroll() {
          this.formattedMessage(m)
        }.constraintSize({maxWidth:'100%'}).align(Alignment.TopStart).scrollBar(BarState.Off).enableScrollInteraction(false)
          .constraintSize({maxHeight:this.measuredMessages.includes(m.key) && !this.longMessages.includes(m.key) ? '100%' : USER_FOLD_HEIGHT})
          .onClick(() => {
            if (this.longMessages.includes(m.key) && this.expandedMessage !== m.key) {
              this.expandedMessage = m.key
              this.newest = false
            }
          })
      }
      if (this.longMessages.includes(m.key)) {
        Button(this.expandedMessage === m.key ? '收起全文' : '展开全文')
          .height(44).alignSelf(ItemAlign.End).padding({left:0,right:8}).fontSize(13).fontColor(accent).backgroundColor(Color.Transparent)
          .onClick(() => {
            this.expandedMessage = this.expandedMessage === m.key ? '' : m.key
            this.newest = false
          })
      }
    }.alignItems(HorizontalAlign.Start).constraintSize({maxWidth:'100%'})
  }

  selectQuote(m: TimelineEntry,start: number,end: number): void {
    if (start === end || start < 0 || end > m.text.length || start > end) { this.selection = undefined; return }
    this.selection = {id:m.key,messageId:m.messageId,origin:m.originThread,text:m.text,start:start,end:end}
  }

  quoteRange(m: TimelineEntry): void {
    const selection = this.selection
    if (!selection || this.pending || this.heldSend || this.dictating || selection.id !== m.key ||
      selection.origin !== m.originThread || selection.text !== m.text || selection.messageId !== m.messageId) return
    const text = assistantQuote(this.session.environmentId || '',m.originThread || this.current,m.messageId,
      m.text,selection.start,selection.end)
    if (!text) { this.feedback = '请选择有效的回复片段，最多 8000 个字符'; return }
    this.insert(text)
    this.quoteMessage = undefined
    this.selection = undefined
    this.focusEditor()
  }

  @Builder
  quotePicker(m: TimelineEntry) {
    Column({space:10}) {
      Row() {
        Button('返回').onClick(() => { this.quoteMessage = undefined; this.selection = undefined })
        Text('选取回复片段').layoutWeight(1).fontColor(ink).textAlign(TextAlign.Center)
        Button('引用').id('quote-selection').enabled(!!this.selection && !this.pending && !this.heldSend)
          .onClick(() => this.quoteRange(m))
      }.width('100%')
      Text('长按选择正文，拖动两端调整引用范围').fontSize(13).fontColor(grey)
      Scroll() {
        Text(m.text).fontSize(16).lineHeight(25).fontColor(ink).width('100%')
          .id('quote-source').copyOption(CopyOptions.LocalDevice)
          .onTextSelectionChange((start: number,end: number) => this.selectQuote(m,start,end))
      }.layoutWeight(1).width('100%')
      if (this.selection) {
        Text('已选 ' + (this.selection.end-this.selection.start) + ' 个字符').fontColor(accent).fontSize(13)
      }
      Button('引用整条回复').enabled(!this.pending && !this.heldSend && m.text.length <= 8000)
        .onClick(() => { this.selectQuote(m,0,m.text.length); this.quoteRange(m) })
    }.width('100%').height('100%').padding(15).backgroundColor(paper)
  }

  @Builder
  messageActions(m: TimelineEntry) {
    Menu() {
      MenuItem({content:'复制全文'}).onClick(() => this.copyCode(m.text,'已复制消息'))
      MenuItem({content:'引用到草稿'}).enabled(!this.pending && !this.heldSend && !this.dictating)
        .onClick(() => {
          if (m.type === 'assistant_message') {
            if (!this.selection || this.selection.id !== m.key || this.selection.text !== m.text) {
              this.selection = undefined
              this.quoteMessage = m
              return
            }
            this.quoteRange(m)
            return
          }
          this.insert(m.text.split('\n').map(line => '> ' + line).join('\n') + '\n\n')
          this.focusEditor()
        })
      if (m.type === 'assistant_message') {
        MenuItem({content:'分享回复'}).enabled(!!m.text.trim()).onClick(() => this.shareReply(m.text))
        MenuItem({content:this.reading === m.key ? '停止朗读' : '朗读'}).enabled(!this.dictating)
          .onClick(() => this.readReply(m))
        if (m.forkable && m.runId && !this.thread()?.lineage?.sideChat) {
          MenuItem({content:'从此轮分支'}).enabled(!this.pending && !this.offline && !this.dictating)
            .onClick(() => this.createFork(m.runId || ''))
        }
      }
    }
  }

  @Builder
  messageRow(m: TimelineEntry) {
    if (m.type === 'user_message') {
      Column({space:3.5}) {
        this.bubble(m)
        if (!m.streaming && (messageTime(m) || m.text.trim())) {
          Row({space:3.5}) {
            if (messageTime(m)) {
              Text(messageTime(m)).fontSize(12).fontColor(grey).fontFamily('monospace')
            }
            if (m.text.trim()) {
              Button('⧉').height(28).width(28).fontSize(13).id('user-copy-message').fontColor(grey).backgroundColor(Color.Transparent)
                .accessibilityText('复制消息').padding(0).onClick(() => this.copyCode(m.text,'已复制消息'))
            }
          }.padding({right:1.75}).id('user-message-footer')
        }
      }.alignItems(HorizontalAlign.End).width('100%')
    } else {
      this.bubble(m)
    }
  }

  @Builder
  bubble(m: TimelineEntry) {
    Column({ space: 5 }) {
      if (m.type !== 'subagent' && m.type !== 'assistant_message' && m.type !== 'user_message' &&
        m.type !== 'notification' && (m.heading || m.state)) {
        Text([m.heading,itemState(m.state)].filter(Boolean).join(' · ')).fontSize(13).fontColor(accent)
      }
      if (m.embeddedTool) {
        McpDocument({session:this.session,app:m.embeddedTool,itemId:m.sourceItemId || m.itemId || '',threadId:m.originThread,conversationThreadId:this.current,
          active:this.active && this.screen==='desk'})
      }
      if (m.streaming) { Text('正在回复…').fontSize(12).fontColor(accent) }
      if (m.attachments?.length) {
        ForEach(m.attachments ?? [],(info: PhotoInfo) => {
          if (info.id && ['image','file'].includes(info.type)) {
            AuxiliaryAttachment({session:this.session,info:info,gallery:m.attachments || [],disabled:!!this.offline})
            Button('保存 · ' + info.name).height(36).fontSize(13).fontColor(accent).backgroundColor(selected)
              .enabled(!this.savingAttachment && !this.offline).onClick(() => this.saveAttachment(info))
          } else Text(info.name || '未知附件').fontSize(13).fontColor(grey)
        },(info: PhotoInfo) => info.id || JSON.stringify(info))
      }
      if (m.type === 'subagent') {
        this.subagentRow(m)
      } else if (m.activity) {
        this.activityView(m)
      } else if (m.type === 'user_message' && m.text) {
        this.sentMessage(m)
      } else if (m.text) {
        ForEach(displayBlocks(m.text), (group: MarkdownBlock[]) => {
          this.markdownBlock(group)
        }, (group: MarkdownBlock[]) => JSON.stringify(group))
      } else if (m.text || m.attachments?.length) {
        Text(m.text || '〔附件〕').fontSize(16).lineHeight(25).fontColor(ink).copyOption(CopyOptions.LocalDevice)
      }
      if (m.type === 'assistant_message' && m.text.trim() && !m.streaming) {
        Row({space:4}) {
          Button('⧉').height(36).width(36).fontSize(16).fontColor(grey).backgroundColor(Color.Transparent)
            .accessibilityText('复制消息').padding(0).onClick(() => this.copyCode(m.text,'已复制消息'))
          Button('↥').height(36).width(36).padding(0).fontSize(18).backgroundColor(Color.Transparent)
            .fontColor(grey).accessibilityText('分享回复').onClick(() => this.shareReply(m.text))
          if (m.forkable && m.runId && !this.thread()?.lineage?.sideChat) {
            Button('⑂').height(36).width(36).padding(0).fontSize(17).backgroundColor(Color.Transparent)
              .fontColor(grey).accessibilityText('从此轮分支').enabled(!this.pending && !this.offline && !this.dictating)
              .onClick(() => this.createFork(m.runId || ''))
          }
          Button(this.reading === m.key ? '停止朗读' : '朗读').height(36).fontSize(12)
            .backgroundColor(Color.Transparent).fontColor(grey).padding({left:4,right:6})
            .enabled(!this.dictating).onClick(() => this.readReply(m))
          if (messageTime(m)) Text(messageTime(m)).fontSize(12).fontColor(grey).fontFamily('monospace')
        }.alignSelf(ItemAlign.Start)
      }
      if (m.diff) {
        Button(this.diffVisible(m.key) ? '收起差异' : '查看差异').height(38).fontColor(accent).backgroundColor(fill)
          .onClick(() => { this.toggleDiff(m.key) })
        if (this.diffVisible(m.key)) {
          Text(m.diff).fontFamily('monospace').fontSize(13).fontColor(ink).copyOption(CopyOptions.LocalDevice)
        }
      }
      if (m.type !== 'subagent' && m.targetThreadId && this.threads.some((thread: Thread) => thread.id === m.targetThreadId && !thread.archivedAt && !thread.deletedAt)) {
        Button('查看相关会话').height(38).fontColor(accent).backgroundColor(fill)
          .enabled(!this.pending).onClick(() => this.open(m.targetThreadId || ''))
      }
      this.runtimeCard(m)
    }.alignItems(HorizontalAlign.Start).constraintSize({maxWidth:m.type === 'user_message' ? '85%' : '100%'})
      .padding(m.type === 'user_message' ? {left:12.25,right:12.25,top:8.75,bottom:8.75} : 0)
      .borderRadius({topLeft:18,topRight:18,bottomLeft:18,bottomRight:18})
      .backgroundColor(m.type === 'user_message' ? $r('app.color.ui_message') : Color.Transparent)
      .bindContextMenu(this.messageActions(m),ResponseType.LongPress)
  }

  openModelPicker(): void {
    if (this.pending || this.heldSend || !this.loaded || this.offline) {
      this.feedback = this.offline || (this.heldSend ? '正在核对上次发送结果' : '会话同步中，请稍候')
      return
    }
    this.getUIContext().getFocusController().clearFocus()
    this.closeEditor()
    this.modelSearch = ''
    this.providerFilter = ''
    this.modelPickerOpen = true
    if (!this.studioProviders.length || this.catalogError) this.loadCatalog()
  }

  availableModels(): Model[] {
    return this.knownModels().filter((model: Model) =>
      this.canSwitchProvider || model.instanceId === this.thread()?.modelSelection.instanceId)
  }

  modelProviders(): string[] {
    return Array.from(new Set<string>(this.availableModels().map((model: Model) => model.instanceId)))
  }

  @Builder
  providerTab(id: string) {
    Button({type:ButtonType.Normal}) {
      if (!id) {
        Text('全部').fontSize(12).fontColor(ink)
      } else if (providerIcon('',id) === 'codex') {
        Image($r('app.media.provider_codex')).width(22).height(22).colorFilter(ink)
      } else if (providerIcon('',id) === 'claude') {
        Image($r('app.media.provider_claude')).width(22).height(22).colorFilter(ink)
      } else if (providerIcon('',id) === 'antigravity') {
        Image($r('app.media.provider_antigravity')).width(22).height(22)
      } else {
        Text(id).fontSize(11).fontColor(ink).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis})
      }
    }.height(46).width(46).padding(3).borderRadius(12)
      .backgroundColor(this.providerFilter === id ? selected : Color.Transparent)
      .accessibilityText(id || '全部提供方').onClick(() => { this.providerFilter = id })
  }

  pickerModels(): Model[] {
    const word = this.modelSearch.trim().toLowerCase()
    return this.availableModels().filter((model: Model) =>
      (!this.providerFilter || model.instanceId === this.providerFilter) &&
      (modelCaption(model).name + ' ' + model.instanceId + ' ' + model.model).toLowerCase().includes(word))
  }

  @Builder
  modelOptions(model: Model) {
    ForEach(modelControls(this.studioProviders,model).filter(control =>
      control.role === 'reasoning' || ['reasoningEffort','thought_level','effort','serviceTier','fastMode'].includes(control.id)),
      (control: ModelControl) => {
      if (control.type === 'select' && control.options?.length) {
        Text(control.id === 'serviceTier' ? '速度' : '推理强度').fontSize(12).fontColor(grey).margin({top:8})
        Flex({wrap:FlexWrap.Wrap}) {
          Button(model.options?.some(item => item.id === control.id) ? '默认' : '✓ 默认')
            .fontSize(13).height(36).margin({right:6,top:5}).fontColor(ink)
            .backgroundColor(model.options?.some(item => item.id === control.id) ? fill : selected)
            .onClick(() => this.chooseModel(selectModelOption(model,control.id)))
          ForEach(control.options, (choice: OptionChoice) => {
            Button((model.options?.some(item => item.id === control.id && item.value === choice.id) ? '✓ ' : '') +
              optionLabel(choice)).fontSize(13).height(36).margin({right:6,top:5}).fontColor(ink)
              .backgroundColor(model.options?.some(item => item.id === control.id && item.value === choice.id) ? selected : fill)
              .onClick(() => this.chooseModel(selectModelOption(model,control.id,choice.id)))
          })
        }.width('100%')
      } else if (control.type === 'boolean') {
        Row() {
          Text(control.label).fontSize(14).fontColor(ink).layoutWeight(1)
          Toggle({type:ToggleType.Switch,isOn:model.options?.some(item => item.id === control.id && item.value === true)})
            .onChange((value: boolean) => this.chooseModel(selectModelOption(model,control.id,value)))
        }.width('100%')
      }
    }, (control: ModelControl) => control.id + JSON.stringify(model))
  }

  @Builder
  modelPicker() {
    Column({space:8}) {
      Row() {
        this.icon('←','关闭模型选择',() => { this.modelPickerOpen = false })
        Column() { SearchField({query:$modelSearch, hint:'查找模型', fieldId:'model-search'}) }.layoutWeight(1)
        this.icon('↻','刷新模型目录',() => this.loadCatalog(),!this.pending)

      }.width('100%')
      if (this.catalogError) Text(this.catalogError).fontSize(13).fontColor(amber)
      if (this.thread() && !this.canSwitchProvider) {
        Text('当前会话仅支持同一提供方内切换').fontColor(grey).fontSize(12)
      }
      if (this.threadProvider()?.showInteractionModeToggle || this.threadProvider()?.supportedRuntimeModes?.length) {
        Button((this.thread()?.interactionMode === 'plan' ? '计划' : '普通') + ' · ' +
          this.permissionLabel(this.thread()?.runtimeMode || '权限') + ' ▾')
          .height(36).fontSize(14).fontColor(ink).backgroundColor(fill)
          .enabled(!this.pending && !this.heldSend && !this.outbox.length).bindMenu(this.modeMenu())
      }
      Row({space:10}) {
        List() {
          ListItem() { this.providerTab('') }
          ForEach(this.modelProviders(), (providerId: string) => {
            ListItem() { this.providerTab(providerId) }
          }, (providerId: string) => providerId)
        }.width(48).height('100%').scrollBar(BarState.Off)
        Divider().vertical(true).color(line)
      List() {
        ForEach(this.pickerModels(), (model: Model) => {
          ListItem() {
            Row({space:8}) {
              if (providerIcon(model.model,model.instanceId) === 'codex') {
                Image($r('app.media.provider_codex')).width(20).height(20).colorFilter(ink)
              } else if (providerIcon(model.model,model.instanceId) === 'claude') {
                Image($r('app.media.provider_claude')).width(20).height(20).colorFilter(ink)
              } else if (providerIcon(model.model,model.instanceId) === 'antigravity') {
                Image($r('app.media.provider_antigravity')).width(20).height(20)
              }
              Column({space:3}) {
                Text(modelCaption(model).name).fontSize(15).fontColor(ink).maxLines(1)
                  .textOverflow({overflow:TextOverflow.Ellipsis})
                Text(model.instanceId).fontSize(12).fontColor(grey).maxLines(1)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              if (this.composerModel()?.instanceId === model.instanceId && this.composerModel()?.model === model.model) {
                Text('✓').fontSize(18).fontColor(ink)
              }
            }.width('100%').padding({left:10,right:10,top:9,bottom:9}).borderRadius(10)
              .backgroundColor(this.composerModel()?.instanceId === model.instanceId &&
                this.composerModel()?.model === model.model ? selected : Color.Transparent)
              .enabled(!this.pending && !this.heldSend && !this.offline)
              .onClick(() => {
                if (this.thread()?.modelSelection.instanceId === model.instanceId &&
                    this.thread()?.modelSelection.model === model.model) {
                  this.chooseModel(this.thread()!.modelSelection)
                } else if (this.composerModel()?.instanceId !== model.instanceId || this.composerModel()?.model !== model.model) {
                  this.chooseModel(model)
                }
                this.modelPickerOpen = false
              })
          }
        }, (model: Model) => model.instanceId + ':' + model.model)
      }.layoutWeight(1).height('100%')
      }.width('100%').layoutWeight(1)
      if (this.composerModel()) {
        Text(modelCaption(this.composerModel()).name + ' · ' + this.composerModel()?.instanceId +
          (this.nextModel ? ' · 下次发送时切换' : ' · 当前模型'))
          .fontSize(15).fontColor(ink).fontWeight(FontWeight.Medium)
        this.modelOptions(this.composerModel()!)
      }

      if (!this.pickerModels().length) Text('没有匹配的模型').fontColor(grey).fontSize(14)
    }.height('100%').width('100%').padding({left:14,right:14,bottom:18,top:6})
      .backgroundColor(paper).alignItems(HorizontalAlign.Start)
  }

  @Builder
  modelIndicator() {
    Row({space: 8}) {
      if ((this.editorExpanded() || this.docked) && !this.keyboardClosedEarly && modelCaption(this.composerModel()).speed > 0) {
        Shape() {
          Path({commands:'M 13 1 Q 16 -1 15 3 L 13 8 H 19 Q 22 8 20 11 L 9 23 Q 6 25 7 21 L 9 16 H 2 Q -1 16 1 13 Z'})
            .fill(ink).strokeWidth(0)
          if (modelCaption(this.composerModel()).speed === 2) {
            Path({commands:'M 18 2 L 17 6 M 22 8 H 24 L 14 22'})
              .fill(Color.Transparent).stroke(ink).strokeWidth(this.getUIContext().px2vp(2)).strokeLineCap(LineCapStyle.Round)
          }
        }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(26),height:this.getUIContext().px2vp(24)})
          .width(20).height(19).flexShrink(0)
          .accessibilityText(modelCaption(this.composerModel()).speed === 2 ? '极速' : '快速')
      }
      if (providerIcon(this.composerModel()?.model || '',this.composerModel()?.instanceId) === 'codex') {
        Image($r('app.media.provider_codex')).width(16).height(16).colorFilter(ink)
      } else if (providerIcon(this.composerModel()?.model || '',this.composerModel()?.instanceId) === 'antigravity') {
        Image($r('app.media.provider_antigravity')).width(17).height(17)
      } else if (providerIcon(this.composerModel()?.model || '',this.composerModel()?.instanceId) === 'claude') {
        Image($r('app.media.provider_claude')).width(16).height(16).colorFilter(ink)
      }
      if ((this.editorExpanded() || this.docked) && !this.keyboardClosedEarly) {
        Text(modelCaption(this.composerModel()).name).fontColor(ink).fontSize(14).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        if (modelCaption(this.composerModel()).effort) {
          Text(modelCaption(this.composerModel()).effort).fontColor(grey).fontSize(13).flexShrink(0)
            .accessibilityText('推理强度 ' + modelCaption(this.composerModel()).effort)
        }
      }
      Text('⌄').fontSize(12).fontColor(grey).flexShrink(0)
    }.width((this.editorExpanded() || this.docked) && !this.keyboardClosedEarly ? 'auto' : 44)
      .constraintSize({maxWidth: this.composerWidth - 144 - (this.photoUri && !this.editorFocused ? 34 : 0)})
      .height(44).padding({left:8,right:8}).justifyContent(FlexAlign.Center)
      .id('composer-model').flexShrink(0)
      .accessibilityText('选择模型，当前 ' + modelCaption(this.composerModel()).name)
      .onClick(() => this.openModelPicker())

  }

  stopSpeech(): void {
    this.dictation.cancel()
    this.reader.stop()
    this.reading = ''
    this.dictating = false
    this.transcript = ''
  }

  startDictation(): void {
    if (this.dictating || this.pending || this.heldSend || !this.current) return
    this.stopSpeech()
    this.getUIContext().getFocusController().clearFocus()
    const id = this.current
    const session = this.session
    const draft = this.draft
    this.dictating = true
    this.transcript = '正在准备麦克风…'
    this.dictation.start(this.getUIContext().getHostContext() as common.UIAbilityContext,
      (text: string) => { this.transcript = text || '正在听…' },
      (text: string, error: string) => {
        if (this.session !== session || this.current !== id || !this.dictating) return
        this.dictating = false
        this.transcript = ''
        if (error) { this.feedback = error; return }
        this.saveDraft((draft ? draft + '\n' : '') + text)
      })
  }

  readReply(row: TimelineEntry): void {
    const stop = this.reading === row.key
    this.stopSpeech()
    if (stop) return
    this.reading = row.key
    this.reader.play(spokenText(row.text),(error: string) => {
      this.reading = ''
      if (error) this.feedback = error
    })
  }

  @Builder
  microphone() {
    Button({type:ButtonType.Normal}) {
      Stack() {
        Column().width(7).height(11).border({width:1.35,color:ink,radius:4}).position({x:4.5,y:0})
        Column().width(13).height(8).border({width:{left:1.35,right:1.35,bottom:1.35},color:ink,
          radius:{bottomLeft:7,bottomRight:7}}).position({x:1.5,y:6})
        Column().width(1.35).height(3).backgroundColor(ink).position({x:7.3,y:14})
      }.width(16).height(17)
    }.width(44).height(44).padding(0).backgroundColor(Color.Transparent).id('composer-mic')
      .accessibilityText('语音输入').enabled(!this.pending && !this.heldSend).onClick(() => this.startDictation())
  }

  measureDraft(): void {
    const context = this.getUIContext()
    const measure = context.getMeasureUtils()
    const text = this.draft
    if (!text) {
      this.editorLayout = composerLayout(this.composerWidth,0,0,false,!!this.photoUri)
      return
    }
    const width = context.px2vp(measure.measureText({textContent:text,fontSize:16}))
    const size = measure.measureTextSize({
      textContent:text, fontSize:16, lineHeight:23, constraintWidth:Math.max(1,this.composerWidth - 24)
    })
    const height = context.px2vp(Number(size.height))
    this.editorLayout = composerLayout(this.composerWidth,width,height,text.includes('\n'),!!this.photoUri)
  }

  editorExpanded(): boolean {
    return this.openingEditor || this.editorFocused || this.keyboardClosedEarly || !!this.editorLayout[0]
  }

  closeEditor(): void {
    clearTimeout(this.focusTimer)
    this.openingEditor = false
    this.editorFocused = false
    this.keyboardClosedEarly = false
    this.editorFocusTime = 0
  }

  editorFocus(): void {
    this.editorFocusTime = Date.now()
    this.editorFocused = true
    this.openingEditor = false
    this.keyboardClosedEarly = false
    const thread = this.current
    this.focusTimer = setTimeout(() => {
      if (!this.editorFocused || !this.active || this.current !== thread || this.screen !== 'desk') return
      this.editorFocusTime = Date.now()
      // Let ArkUI finish attaching the input client before opening the keyboard.
      inputMethod.getController().showTextInput().catch(() => {
        if (this.current === thread && this.editorFocused) this.keyboardClosedEarly = true
      })
    }, 160)
  }

  editorBlur(): void {
    // Keep the draft accessible if the IME closes immediately after a focus request.
    const early = this.editorFocusTime > 0 && Date.now() - this.editorFocusTime < 350
    this.closeEditor()
    this.keyboardClosedEarly = early
  }

  confirmClearDraft(): void {
    const thread = this.current
    const draft = this.draft
    this.getUIContext().showAlertDialog({
      title:'清空草稿？', message: draft.slice(0,120),
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:'清空',action:() => {
        if (this.current !== thread || this.draft !== draft || this.pending || this.heldSend) return
        this.saveDraft('')
        this.closeEditor()
      }}
    })
  }

  focusEditor(): void {
    if (this.pending || this.heldSend || this.dictating) return
    this.openingEditor = true
    this.keyboardClosedEarly = false
    const thread = this.current
    clearTimeout(this.focusTimer)
    this.focusTimer = setTimeout(() => {
      if (this.current !== thread || !this.active || this.screen !== 'desk' || this.dictating ||
          this.sidebarVisible() && !this.docked || this.modelPickerOpen || this.pending || this.heldSend) {
        this.closeEditor()
        return
      }
      this.getUIContext().getFocusController().requestFocus('composer-area')
      this.multiLine.caretPosition(this.draft.length)
    }, 80)
  }

  canSteer(): boolean {
    return !!this.steerableRunId && this.steerableRunId === this.thread()?.activeRunId &&
      !this.thread()?.latestRunStopRequested && !this.queued.length && !this.nextModel && !this.offline && !this.outbox.length
  }

  showStop(): boolean {
    return !this.draft.trim() && !this.photoUri && !!this.thread()?.activeRunId &&
      !!this.environment?.capabilities?.threadStop && !this.offline && !this.outbox.length
  }

  sendToQueue(): boolean {
    return !!this.thread()?.activeRunId && (this.followUpMode === 'queue' || !this.canSteer())
  }

  @Builder
  sendChoices() {
    Menu() {
      if (this.canSteer() && this.canSend()) {
        MenuItem({content:'Steer · 补充当前运行'}).onClick(() => this.send())
        MenuItem({content:'排队 · 下一轮发送'}).onClick(() => this.send(true))
      }
    }
  }

  @Builder
  sendButton() {
    Button({type:ButtonType.Normal}) {
      if (this.pending) {
        LoadingProgress().width(22).height(22).color(grey)
      } else {
        Text(this.showStop() ? '■' : this.offline || this.outbox.length ? '⇧' :
          this.thread()?.activeRunId ? (this.sendToQueue() ? '≡' : '↰') : '↑')
          .fontSize(this.showStop() ? 13 : 21).fontColor(onAccent).fontWeight(FontWeight.Medium)
          .backgroundColor(this.showStop() ? failureColor : ink).width(30).height(30)
          .borderRadius(16).textAlign(TextAlign.Center)
      }
    }.width(44).height(44).padding(0).backgroundColor(Color.Transparent)
      .id('composer-send').accessibilityText(this.showStop() ? '请求停止当前运行' : this.offline || this.outbox.length ? '离线排队' :
        this.thread()?.activeRunId ? (this.sendToQueue() ? '排队' : 'Steer，长按选择排队') : '发送')
      .enabled(!this.pending && (this.showStop() ? !this.thread()?.latestRunStopRequested :
        this.offline || this.outbox.length ? !!this.thread() && !!this.draft.trim() && !this.heldSend &&
          !!this.session.environmentId : this.canSend()))
      .onClick(() => {
        if (this.showStop()) this.confirmStop()
        else this.send(this.sendToQueue())
      })
      .bindContextMenu(this.sendChoices(),ResponseType.LongPress)
  }

  @Builder
  attachmentButton() {
    Button('＋',{type:ButtonType.Normal}).fontSize(22).width(44).height(44).padding(0)
      .fontColor(ink).backgroundColor(Color.Transparent).accessibilityText('添加图片或常用指令')
      .enabled(!this.pending).bindMenu(this.actions)
  }

  @Builder
  composer() {
    Column({space:0}) {
      if (this.photoUri && (this.editorFocused || this.dictating)) {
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
      if (this.plannedPermission) {
        Row() {
          Text('空闲后切换至' + this.permissionLabel(this.plannedPermission)).fontSize(12).fontColor(grey).layoutWeight(1)
          Button('取消切换').height(32).fontSize(12).backgroundColor(fill).fontColor(ink)
            .onClick(() => { this.plannedPermission = '' })
        }.width('100%').padding({left:12})
      }
      if (this.dictating) {
        Row({space:5}) {
          this.icon('×','取消听写',() => this.stopSpeech())
          Text(this.transcript).fontSize(15).fontColor(ink).maxLines(2)
            .textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
          Button('完成听写').fontSize(13).height(32).backgroundColor(ink).fontColor(onAccent)
            .onClick(() => this.dictation.finish())
        }.height(44).width('100%')
      } else {
        Column() {
          if (this.openingEditor || this.editorFocused) {
            TextArea({placeholder:'问点什么',text:this.draft,controller:this.multiLine})
              .type(TextAreaType.NORMAL).enableAutoFill(false)
              .fontSize(16).lineHeight(23).fontColor(ink).placeholderColor(grey)
              .backgroundColor(Color.Transparent).padding({left:12,right:12,top:6,bottom:6})
              .width('100%').height(this.editorLayout[2]).enableKeyboardOnFocus(false)
              .enabled(!this.pending && !this.heldSend).id('composer-area')
              .enterKeyType(this.sendOnEnter ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
              .onSubmit(() => {
                if (this.sendOnEnter && !this.showStop() && !this.pending && !this.dictating && !this.heldSend &&
                  this.canSend()) this.send(this.sendToQueue())
              })
              .onFocus(() => this.editorFocus())
              .onBlur(() => this.editorBlur())
              .onChange((value: string) => this.saveDraft(value))
          } else if (this.editorExpanded()) {
            Text(this.draft || '问点什么').fontSize(16).lineHeight(23).fontColor(this.draft ? ink : grey)
              .width('100%').height(this.editorLayout[2]).padding({left:12,right:12,top:6,bottom:6})
              .maxLines(4).textOverflow({overflow:TextOverflow.Ellipsis})
              .enabled(!this.pending && !this.heldSend).id('composer-preview').onClick(() => this.focusEditor())
          }
          Row({space:4}) {
            this.attachmentButton()
            if (this.keyboardClosedEarly) {
              Button('切换键盘').fontSize(13).height(36).padding({left:6,right:6})
                .backgroundColor(Color.Transparent).fontColor(ink).onClick(() => this.keyboardPicker.open())
              this.icon('⌃','收起输入',() => this.closeEditor())
              Blank()
            } else if (this.editorExpanded()) {
              Blank()
            } else {
              Button({type:ButtonType.Normal}) {
                Text(this.draft || '问点什么').fontSize(16).fontColor(this.draft ? ink : grey)
                  .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).width('100%')
              }.backgroundColor(Color.Transparent).height(44).layoutWeight(1).padding({left:4,right:4})
                .enabled(!this.pending && !this.heldSend).id('composer-input')
                .onClick(() => this.focusEditor())
            }
            if (this.photoUri && !this.editorFocused && !this.keyboardClosedEarly) {
              Row() {
                if (this.attachmentImage) {
                  Image(this.photoUri).width(30).height(30).borderRadius(8).objectFit(ImageFit.Cover)
                } else {
                  Image($r('app.media.tool_file')).width(18).height(18).colorFilter(ink)
                }
              }.height(44).width(34).justifyContent(FlexAlign.Center).accessibilityText(this.attachmentName)
                .onClick(() => this.focusEditor())
            }
            this.modelIndicator()
            if (this.editorExpanded()) { this.microphone() }
            this.sendButton()
          }.width('100%').height(44).margin({top:this.editorExpanded() ? 4 : 0})
        }.width('100%')
          .onAreaChange((old: Area,current: Area) => {
            const width = Number(current.width)
            if (width > 0 && width !== this.composerWidth) {
              this.composerWidth = width
              this.measureDraft()
            }
          })
      }
    }.width('100%').padding({left:0,right:0,top:1,bottom:1})
      .border({ width:1,color:line,radius:this.editorExpanded() ? 20 : 26 }).backgroundColor(fill)
  }

  @Builder
  renameSheet() {
    Column({space:14}) {
      Text('重命名会话').fontWeight(FontWeight.Medium).fontSize(18).fontColor(ink)
      TextInput({text:this.renameText,placeholder:'会话标题'}).fontSize(16).height(46)
        .backgroundColor(fill).fontColor(ink).onChange((text: string) => { this.renameText = text })
      Row({space:12}) {
        Button('取消').layoutWeight(1).fontColor(ink).backgroundColor(fill).onClick(() => { this.renaming = false })
        Button('保存').layoutWeight(1).backgroundColor(accent).fontColor(onAccent)
          .enabled(!!this.renameText.trim() && this.renameText.trim() !== this.thread()?.title && !this.pending && !this.offline)
          .onClick(() => {
            this.renaming = false
            this.editThread('thread.metadata.update','重命名',this.renameText)
          })
      }.width('100%')
    }.width('100%').padding(20).backgroundColor(paper)
  }

  @Builder
  workspaceMenu() {
    Menu() {
      MenuItem({content:'终端'}).onClick(() => this.openTerminal())
      MenuItem({content:'Git 与关联 PR'}).onClick(() => {
        this.openWorkspace(this.thread()?.projectId || '')
        if (this.screen === 'workspace') this.screen = 'git'
      })
      MenuItem({content:'项目文件'}).onClick(() => this.openWorkspace(this.thread()?.projectId || ''))
      if (this.environment?.capabilities?.pullRequests) {
        MenuItem({content:'PR'}).onClick(() => this.openWorkspace(this.thread()?.projectId || '','pr'))
      }
      if (this.environment?.capabilities?.issues) {
        MenuItem({content:'问题'}).onClick(() => this.openWorkspace(this.thread()?.projectId || '','issues'))
      }
      MenuItem({content:'在浏览器打开工作台'}).onClick(() => this.openOfficial())
    }
  }

  @Builder
  threadActions() {
    Menu() {
      MenuItem({content:'加入分组'}).onClick(() => this.showThreadTools('加入分组',[this.current]))
      MenuItem({content:'工作空间'}).onClick(() => this.showThreadTools('工作空间',[this.current]))
      MenuItem({content:'后台工作'}).onClick(() => this.showThreadTools('后台工作',[this.current]))
      MenuItem({content:'浏览器预览'}).onClick(() => this.showPreview('browser'))
      MenuItem({content:'设备预览'}).onClick(() => this.showPreview('device'))
      MenuItem({content:'本地预览'}).onClick(() => this.showPreview('local'))
      MenuItem({content:'子代理'}).onClick(() => this.showThreadTools('子代理',[this.current]))
      MenuItem({content:'交接会话'}).onClick(() => this.showThreadTools('交接会话',[this.current]))
      MenuItem({content:'访客共享'}).onClick(() => this.showThreadTools('访客共享',[this.current]))
      if (this.environment?.capabilities?.threadPinning) {
        MenuItem({content:this.thread()?.pinnedAt ? '取消置顶' : '置顶'})
          .onClick(() => this.editThread(this.thread()?.pinnedAt ? 'thread.unpin' : 'thread.pin','更改置顶'))
      }
      if (this.environment?.capabilities?.threadSnooze) {
        MenuItem({content:this.thread()?.snoozedUntil ? '结束稍后提醒' : '一小时后提醒'})
          .onClick(() => this.editThread(this.thread()?.snoozedUntil ? 'thread.unsnooze' : 'thread.snooze','稍后提醒'))
      }
      MenuItem({content:'重命名会话'}).onClick(() => {
        this.renameText = this.thread()?.title || ''
        this.renaming = true
      })
      MenuItem({content:'标为未读'}).onClick(() => this.editThread('thread.mark-unread','标为未读'))
      MenuItem({content:'归档会话'}).onClick(() => this.editThread('thread.archive','归档此会话？'))
      MenuItem({content:'选择模型'}).onClick(() => this.openModelPicker())
      MenuItem({content:'终端'}).onClick(() => this.openTerminal())
      if (this.thread()?.lineage?.sideChat) {
        MenuItem({content:'返回主会话'}).onClick(() => this.open(this.mainId()))
      } else if (this.environment?.capabilities?.sideChats) {
        if (this.wide && !this.filePanel() && this.thread()?.lineage?.relationshipToParent !== 'subagent') {
          MenuItem({content:this.showCompanion() ? '收起侧聊面板' : '显示侧聊面板'})
            .onClick(() => this.toggleCompanion())
        }
        MenuItem({content:'新建侧聊'}).enabled(canStartSideChat(this.thread())).onClick(() => this.createFork())
        ForEach(this.sideRows(), (side: Thread) => {
          MenuItem({content:'侧聊 · ' + side.title}).onClick(() => this.open(side.id))
        }, (side: Thread) => side.id + side.title)
      }
      this.modeItems()
    }
  }

  @Builder
  modeItems() {
    if (this.threadProvider()?.showInteractionModeToggle) {
      MenuItem({content:'普通模式'}).selected(this.thread()?.interactionMode !== 'plan')
        .onClick(() => this.setThreadPreference('thread.interaction-mode.set','default'))
      MenuItem({content:'计划模式'}).selected(this.thread()?.interactionMode === 'plan')
        .onClick(() => this.setThreadPreference('thread.interaction-mode.set','plan'))
    }
    ForEach(this.threadProvider()?.supportedRuntimeModes ?? [],(mode: string) => {
      MenuItem({content:'权限 · ' + this.permissionLabel(mode)}).selected(mode === this.thread()?.runtimeMode)
        .onClick(() => this.setThreadPreference('thread.runtime-mode.set',mode))
    },(mode: string) => mode)
  }

  @Builder
  modeMenu() {
    Menu() { this.modeItems() }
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
                if (row.type === 'subagent') {
                  this.subagentRow(row)
                } else if (row.activity) {
                  this.activityView(row)
                } else if (row.type === 'assistant_message' || row.type === 'user_message') {
                  ForEach(displayBlocks(row.text), (group: MarkdownBlock[]) => {
                    this.markdownBlock(group)
                  }, (group: MarkdownBlock[]) => JSON.stringify(group))
                } else {
                  if (row.heading) Text(row.heading).fontSize(13).fontColor(accent)
                  Text(row.text || itemState(row.state)).fontSize(15).fontColor(ink).copyOption(CopyOptions.LocalDevice)
                }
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
  queuedModels(row:QueuedRun) {
    Menu() {
      if (row.modelSelection) {
        MenuItem({content:'恢复原模型'}).onClick(() => {
          this.queuedModel=row.modelSelection
          this.rememberEdit()
        })
      }
      ForEach(this.knownModels(),(item:Model) => {
        MenuItem({content:modelCaption(item).name+' · '+item.instanceId})
          .enabled(!this.pending && !this.offline && this.editQueuedId===row.id)
          .onClick(() => { this.queuedModel=item; this.rememberEdit() })
      },(item:Model)=>JSON.stringify(item))
    }
  }

  @Builder
  queueView() {
    Column({ space:6 }) {
      Button((this.queueExpanded ? '收起队列' : '查看队列') + ' · ' + this.queued.length)
        .height(35).fontSize(13).fontColor(accent).backgroundColor(fill)
        .onClick(() => { this.queueExpanded = !this.queueExpanded })
      if (this.editQueuedId && !this.queued.some((row: QueuedRun) => row.id === this.editQueuedId)) {
        Text('原运行已离开队列，保留你的修改').fontSize(13).fontColor(amber)
        Row({space:8}) {
          Button('复制修改').height(36).onClick(() => this.copyCode(this.editQueuedText,'已复制队列草稿'))
          Button('放弃修改').height(36).onClick(() => this.discardEdit())
        }
      }
      if (this.queueExpanded) {
        Scroll() {
          Column({ space:8 }) {
            ForEach(this.queued,(row: QueuedRun) => {
              Column({ space:4 }) {
                Text((row.held ? '已暂停' : '排队中') +
                  (row.modelSelection ? ' · ' + modelCaption(row.modelSelection).name : '') +
                  (row.text ? ' · ' + row.text : ''))
                  .fontSize(13).fontColor(ink).maxLines(4).textOverflow({overflow:TextOverflow.Ellipsis})
                if (!row.guest && row.id === this.editQueuedId) {
                  Button((this.queuedModel ? modelCaption(this.queuedModel).name : '跟随会话') + ' ⌄')
                    .id('queue-model-'+row.id).height(40).fontSize(14).fontColor(ink).backgroundColor(fill)
                    .accessibilityText('仅本条排队消息的模型').enabled(!this.pending && !this.offline && !!this.queuePriorModel)
                    .bindMenu(this.queuedModels(row))
                  TextArea({text:this.editQueuedText,placeholder:'编辑排队消息'}).height(64)
                    .enabled(!this.pending).id('queue-editor')
                    .onChange((text: string) => { this.editQueuedText = text; this.rememberEdit() })
                  Button('放弃修改').height(36).enabled(!this.pending).onClick(() => this.discardEdit())
                  Button('保存修改').height(36).enabled(!this.pending && !this.offline)
                    .onClick(() => this.queueControl(row,'queued-run.edit','保存队列中的修改'))
                }
                if (this.queued.length > 1) {
                  Row({space:4}) {
                    Button('↑').height(36).width(36).padding(0).accessibilityText('上移')
                      .enabled(this.queued[0].id !== row.id && !this.pending && !this.offline).onClick(() => this.moveQueued(row,-1))
                    Button('↓').height(36).width(36).padding(0).accessibilityText('下移')
                      .enabled(this.queued[this.queued.length-1].id !== row.id && !this.pending && !this.offline).onClick(() => this.moveQueued(row,1))
                  }
                }
                Row({space:4}) {
                  Button('编辑').id('queue-edit-'+row.id).height(40).fontSize(13).enabled(!this.pending && !this.offline && !row.guest && row.text !== undefined && !this.editQueuedId)
                    .onClick(() => this.editQueue(row))
                  Button('开始').height(32).fontSize(12).enabled(!this.pending && !this.offline && this.actionUnconfirmed !== row.id && this.editQueuedId !== row.id)
                    .onClick(() => this.queueControl(row,'queued-run.start','开始此排队运行'))
                  Button('取消').height(32).fontSize(12).enabled(!this.pending && !this.offline && this.actionUnconfirmed !== row.id && this.editQueuedId !== row.id)
                    .onClick(() => this.queueControl(row,'queued-run.cancel','取消此排队运行'))
                }
              }.width('100%').alignItems(HorizontalAlign.Start).padding(8).backgroundColor(fill)
            },(row: QueuedRun) => JSON.stringify([row,row.id===this.editQueuedId]))
          }.width('100%')
        }.width('100%').constraintSize({maxHeight:this.editQueuedId?240:150})
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({left:12,right:12})
  }

  mainId(): string {
    const thread = this.thread()
    return thread?.lineage?.sideChat ? thread.lineage.parentThreadId || '' : this.current
  }

  sideRows(): Thread[] {
    return sideChats(this.threads,this.mainId())
  }

  companionId(): string {
    if (this.thread()?.lineage?.sideChat) return this.mainId()
    const sides = this.sideRows()
    return sides.find(row => row.id === this.sideId)?.id || sides[0]?.id || ''
  }

  toggleCompanion(): void {
    this.sideOpen = !this.sideOpen
    if (this.showCompanion()) this.refreshPreview(this.epoch)
  }

  async refreshPreview(run: number): Promise<void> {
    const id = this.companionId()
    if (!id || id === this.current) return
    if (id !== this.previewId) {
      this.previewId = id
      this.previewLines = []
      this.previewFollow = true
      this.previewError = ''
    }
    try {
      const feed = await fetchFeed(this.session,id,false)
      if (run !== this.epoch || id !== this.companionId() || !this.showCompanion()) return
      this.previewLines = previewMessages(feed.lines)
      this.previewError = ''
      if (this.previewFollow) {
        setTimeout(() => {
          if (run === this.epoch && this.showCompanion() && this.previewId === id) {
            this.previewScroll.scrollEdge(Edge.Bottom)
          }
        },80)
      }
    } catch (e) {
      if (run === this.epoch && this.previewId === id) this.previewError = '会话暂时无法读取'
    }
  }

  async createFork(runId: string = ''): Promise<void> {
    const source = this.thread()
    const session = this.session
    const prefs = this.prefs
    if (!source || this.pending || this.offline || !this.loaded || !prefs) return
    if (runId) {
      if (!this.lines.some(row => row.runId === runId && row.forkable)) return
    } else if (!canStartSideChat(source) || !this.environment?.capabilities?.sideChats) return
    this.pending = true
    const key = runId ? 'fork:' + this.draftKey(source.id) + ':' + encodeURIComponent(runId) :
      'side:' + this.draftKey(source.id)
    try {
      const previous = prefs.getSync(key,'') as string
      const fork = previous ? JSON.parse(previous) as ThreadFork : runId ?
        forkAtRun(source.id,util.generateRandomUUID(),util.generateRandomUUID(),runId,source.title + ' · 分支') :
        sideChatFork(source.id,util.generateRandomUUID(),util.generateRandomUUID())
      if (fork.sourceThreadId !== source.id || !fork.targetThreadId || !fork.commandId) {
        throw new Error('无法核对分支创建记录')
      }
      const shell = await fetchShell(session,source.id)
      const fresh = shell.threads.find(row => row.id === source.id)
      if (this.session !== session || this.current !== source.id || !this.active ||
          !acceptSnapshot(this.shellVersion,shell) || !fresh || fresh.archivedAt || fresh.deletedAt ||
          (!runId && !canStartSideChat(fresh))) {
        throw new Error('主会话已变更，请刷新后重试')
      }
      if (!shell.threads.some(row => row.id === fork.targetThreadId && row.lineage?.parentThreadId === source.id)) {
        prefs.putSync(key,JSON.stringify(fork))
        await prefs.flush()
        if (!this.active || this.session !== session || this.current !== source.id) return
        await dispatch(session,fork)
      }
      prefs.deleteSync(key)
      await prefs.flush()
      if (this.session === session && this.current === source.id && this.active) {
        this.pending = false
        this.open(fork.targetThreadId)
      }
    } catch (e) {
      if (e instanceof CommandRejected) {
        prefs.deleteSync(key)
        await prefs.flush().catch(() => {})
      }
      this.feedback = (e as Error).message
    } finally {
      this.pending = false
      if (this.session === session && this.current === source.id) this.sync()
    }
  }

  @Builder
  companion() {
    Column({space:6}) {
      Row({space:5}) {
        Text(this.thread()?.lineage?.sideChat ? '主会话' : 'Side Chat')
          .fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink).layoutWeight(1)
        if (!this.thread()?.lineage?.sideChat) {
          this.icon('＋','新建侧聊',() => this.createFork(),!this.pending && canStartSideChat(this.thread()))
        }
        this.icon('×','关闭分栏',() => this.toggleCompanion(),!this.pending)
      }.width('100%')
      if (!this.thread()?.lineage?.sideChat && this.sideRows().length > 1) {
        Scroll() {
          Row({space:6}) {
            ForEach(this.sideRows(), (side: Thread) => {
              Button(side.title + ' · ' + timeLabel(side.updatedAt)).fontSize(12).height(34)
                .fontColor(ink).backgroundColor(side.id === this.companionId() ? selected : fill)
                .onClick(() => { this.sideId = side.id; this.refreshPreview(this.epoch) })
            }, (side: Thread) => side.id + side.updatedAt)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }
      if (this.companionId()) {
        if (this.thread()?.lineage?.sideChat || this.sideRows().length === 1) {
          Text(this.threads.find(row => row.id === this.companionId())?.title || '').fontSize(13)
            .fontColor(grey).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis}).width('100%')
        }
        if (this.previewId === this.companionId() && this.previewLines.length) {
          AuxiliaryInspector({lines:this.previewLines,title:this.threads.find((row:Thread)=>row.id===this.companionId())?.title || '会话'})
        }
        if (this.previewError) Text(this.previewError).fontSize(13).fontColor(amber)
        if (this.previewId === this.companionId() && !this.previewLines.length && !this.previewError) {
          Text('暂无可预览的消息').fontSize(13).fontColor(grey)
        }
        List({space:14,scroller:this.previewScroll}) {
          ForEach(this.previewLines, (row: TimelineEntry) => {
            ListItem() {
              Column() {
                if (row.type === 'assistant_message') {
                  ForEach(displayBlocks(row.text), (group: MarkdownBlock[]) => {
                    this.markdownBlock(group)
                  }, (group: MarkdownBlock[]) => JSON.stringify(group))
                } else {
                  Text(row.text || '〔附件〕').fontSize(14).fontColor(ink).lineHeight(22).padding(10)
                    .maxLines(4).textOverflow({overflow:TextOverflow.Ellipsis}).backgroundColor(fill).borderRadius(12)
                }
              }.alignItems(HorizontalAlign.Start).width('100%')
            }
          }, (row: TimelineEntry) => JSON.stringify(row))
        }.layoutWeight(1).width('100%').onDidScroll(() => { this.previewFollow = this.previewScroll.isAtEnd() })
        Button(this.thread()?.lineage?.sideChat ? '回到主会话' : '进入侧聊')
          .width('100%').height(42).fontSize(14).fontColor(ink).backgroundColor(selected)
          .enabled(!this.pending).onClick(() => this.open(this.companionId()))
      } else {
        Column({space:10}) {
          Text('从主会话最近的稳定节点发起侧聊').fontSize(14).fontColor(grey)
          Button('新建侧聊').height(40).fontSize(14).fontColor(ink).backgroundColor(selected)
            .enabled(!this.pending && !this.offline && canStartSideChat(this.thread())).onClick(() => this.createFork())
        }.layoutWeight(1).justifyContent(FlexAlign.Center).width('100%')
      }
    }.width(this.companionWidth()).height('100%').padding({left:12,right:12,bottom:10,top:5})
      .border({width:{left:1,right:1},color:line}).backgroundColor(paper)
  }

  @Builder
  detail() {
    Column() {
      Row({ space: 3 }) {
        if (!this.wide || !this.docked || !this.sidebarVisible()) {
          this.icon(this.wide ? '◫' : '←',this.wide ? '展开侧栏' : '返回会话列表',() => this.toggleSidebar(),!this.pending)
        }
        Column({ space: 0 }) {
          Text(this.thread()?.title || '正在打开…').fontSize(this.wide ? 20 : 21).fontWeight(FontWeight.Normal).fontColor(ink)
            .maxLines(this.titleExpanded ? (this.thread()?.title.length || 1) : 1)
            .textOverflow({ overflow: this.titleExpanded ? TextOverflow.Clip : TextOverflow.Ellipsis })
            .width('100%').constraintSize({ minHeight: 24 })
            .accessibilityDescription(this.titleExpanded ? '收起会话标题' : '展开完整会话标题')
            .onClick(() => {
              if (!this.thread()?.title) return
              this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, () => {
                this.titleExpanded = !this.titleExpanded
              })
            })
          Text(this.projectName(this.thread()?.projectId || '') +
            (this.offline || this.refreshing ? ' · ' + this.connectionPhase() : (this.environment?.label ? ' · ' + this.environment.label : '')))
            .fontSize(12).fontColor(grey).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.constraintSize({maxWidth:this.wide ? '56%' : '100%'}).layoutWeight(1).alignItems(HorizontalAlign.Start).padding({ left: this.wide ? 12 : 2 })
        if (this.thread()?.lineage?.sideChat) {
          this.icon('‹','返回主会话',() => this.open(this.mainId()),!this.pending)
        } else if (this.sideOpen && !this.filePanel() && this.wide && this.environment?.capabilities?.sideChats &&
          this.thread()?.lineage?.relationshipToParent !== 'subagent') {
          Button(this.showCompanion() ? '收起侧聊' : 'Side Chat').height(40).fontSize(13).padding({left:8,right:8})
            .backgroundColor(fill).fontColor(ink).enabled(!this.pending)
            .onClick(() => {
              if (this.contentWidth() < 940 && this.sidebarVisible()) this.wideSidebarOpen = false
              this.toggleCompanion()
            })
        }
        Button('⌄').width(26).height(44).padding(0).fontSize(16).fontColor(ink).backgroundColor(Color.Transparent)
          .id('thread-actions-open').accessibilityText('会话操作').enabled(!this.pending && !this.offline && this.loaded).bindMenu(this.threadActions())
          .bindSheet(this.renaming,this.renameSheet(),{height:SheetSize.FIT_CONTENT,showClose:false,onDisappear:() => { this.renaming = false }})
        if (this.wide) { Blank() }
        Button({type:ButtonType.Normal}) {
          Shape() {
            Path({commands:'M 3 6 Q 3 4 5 4 H 10 L 13 7 H 20 Q 22 7 22 9 V 18 Q 22 20 20 20 H 5 Q 3 20 3 18 Z'})
              .fill(Color.Transparent).stroke(ink).strokeWidth(this.getUIContext().px2vp(2)).strokeLineJoin(LineJoinStyle.Round)
          }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(24),height:this.getUIContext().px2vp(24)})
            .width(22).height(22)
        }.width(46).height(44).padding(0).backgroundColor(Color.Transparent).id('project-files').accessibilityText('项目文件')
          .enabled(!this.pending && !this.offline).onClick(() => {
          if (this.filePanel()) this.closeWorkspace()
          else this.openWorkspace(this.thread()?.projectId || '')
        })
        Button({type:ButtonType.Normal}) {
          Shape() {
            Path({commands:'M 6 8 V 16 M 6 10 Q 6 14 12 14 Q 18 14 18 10 V 8 M 6 8 A 2.5 2.5 0 1 1 6.1 8 M 6 16 A 2.5 2.5 0 1 0 6.1 16 M 18 8 A 2.5 2.5 0 1 1 18.1 8'})
              .fill(Color.Transparent).stroke(ink).strokeWidth(this.getUIContext().px2vp(1.8))
          }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(24),height:this.getUIContext().px2vp(24)})
            .width(22).height(22)
        }.height(44).width(46).padding(0).backgroundColor(Color.Transparent)
          .id('project-actions-menu').accessibilityText('项目操作').enabled(!this.pending && !this.offline).bindMenu(this.workspaceMenu())
        Button('>_',{type:ButtonType.Normal}).width(24).height(19).padding(0).borderRadius(3).fontSize(12).margin({left:9,right:4})
          .fontFamily('monospace').fontColor(ink).backgroundColor(Color.Transparent).border({width:1.5,color:ink})
          .accessibilityText('终端').enabled(!this.pending && !this.offline).onClick(() => this.openTerminal())
      }.width('100%').padding({ left: this.docked ? 40 : 6, right: 16, top: 0, bottom: 0 }).height(60).backgroundColor(fill)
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
      if (this.outbox.length) {
        Scroll() {
          Column({space:4}) {
            ForEach(this.outbox,(row: OfflineEntry) => {
              Row({space:8}) {
                Text((row.attempted ? '核对回执' : row.error ? '发送暂停' : '手机队列') + ' · ' + row.command.text)
                  .fontSize(13).fontColor(grey).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
                if (!row.attempted) {
                  Button('取消').height(32).fontSize(12).fontColor(ink).backgroundColor(fill)
                    .enabled(!this.pending).onClick(() => this.cancelOffline(row))
                }
              }.width('100%')
            }, (row: OfflineEntry) => row.command.commandId + row.attempted + row.error)
          }.width('100%')
        }.constraintSize({maxHeight:120}).width('100%').padding({left:14,right:14})
      }
      if (this.queued.length || this.editQueuedId) this.queueView()
      if (this.limited) {
        Button('加载更早消息').height(37).backgroundColor(Color.Transparent).fontColor(accent).fontSize(13)
          .onClick(() => { this.allHistory = true; this.sync() })
      }
      if (this.lines.length) {
        List({ space: 20, scroller: this.scroll }) {
          ForEach(this.lines, (m: TimelineEntry) => {
            ListItem() {
              Row() { this.messageRow(m) }.width('100%')
                .justifyContent(m.type === 'user_message' ? FlexAlign.End : FlexAlign.Start)
            }
          }, (m: TimelineEntry) => JSON.stringify(m))
        }.width('100%').layoutWeight(1).padding({ top: 13, bottom: 12, left: this.wide ? 40 : 20, right: this.wide ? 32 : 16 })
          .onScrollIndex((start: number) => {
            this.firstVisible = start
            if (!this.newest) this.positions.set(this.current, start)
          })
          .onDidScroll(() => {
            this.newest = !this.expandedActivity && !this.expandedMessage && this.scroll.isAtEnd()
            if (this.newest) this.positions.delete(this.current)
            else this.positions.set(this.current, this.firstVisible)
          })
        if (!this.newest) {
          Button('↓ 最新消息').height(34).fontSize(13).backgroundColor(fill).fontColor(accent)
            .onClick(() => {
              this.expandedActivity = ''
              this.expandedTool = ''
              this.expandedMessage = ''
              this.newest = true
              this.scroll.scrollEdge(Edge.Bottom)
            })
        }
      } else {
        Column() {
          Text(this.loaded ? '从一条消息开始' : (this.offline ? '尚未取得消息记录' : '正在读取消息…'))
            .fontSize(15).fontColor(grey)
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      }
      if (this.spectator) {
        Text('只读会话 · 当前连接没有会话操作权限').fontColor(grey).fontSize(14).width('100%').padding(14)
      } else {
      Column() { this.composer() }.width('100%').padding({ left:this.wide ? 14 : 12,right:this.wide ? 14 : 12,bottom:4,top:2 })
      }
    }.backgroundColor(paper).height('100%').layoutWeight(1)
  }

  build() {
    Column() {
      if (this.screen === 'loading') {
        LoadingProgress().width(42).color(accent)
      } else if (this.screen === 'pair') {
        this.connectView()
      } else if (this.quoteMessage) {
        this.quotePicker(this.quoteMessage)
      } else if (this.screen === 'settings') {
        this.settingsView()
      } else if (this.screen === 'workflows') {
        this.workflowView()
      } else if (this.screen === 'secret') {
        this.secretView()
      } else if (this.screen==='unknownRoute') {
        Scroll() {
          Column({space:16}) {
            Text('找不到页面').fontSize(30).fontWeight(FontWeight.Bold).fontColor(ink)
            Button('返回首页').height(48).id('missing-home').backgroundColor(accent).fontColor(onAccent)
              .onClick(()=>this.exitUnknownPage())
          }.width('100%').alignItems(HorizontalAlign.Start).padding({left:24,right:24,top:32,bottom:32})
        }.height('100%').width('100%').backgroundColor(paper)
      } else if (this.screen === 'archive') {
        this.archiveView()
      } else if (this.screen === 'threadTools') {
        ThreadTools({session:this.session,rows:this.threads,projects:this.projects,ids:this.toolThreads,initial:this.toolRoute,
          canInterrupt:!!this.environment?.capabilities?.threadStop && !this.pending && !this.offline,
          showWatch:(pr:BackgroundPull)=>this.showWatch(pr), waitingFor:this.actionUnconfirmed, interrupt:(item:Thread) => this.stopAgent(item),
          inspectRun:(id:string) => { this.leaveThreadTools(); this.enterWorkflows(id) },
          close:() => this.leaveThreadTools(), navigate:(id:string) => { this.leaveThreadTools(); this.open(id) },
          backHandler:(handler?:() => void) => { this.toolBack=handler }})
      } else if (this.screen === 'git' && this.workspaceProject) {
        ReviewPanel({session:this.session,projectId:this.workspaceProject.id,source:this.watchSource,threadId:this.current,
          cwd:this.markdownRoot(),links:JSON.stringify(this.thread()?.pullRequests || []),
          quoteReview:(value:string) => {
            if (!this.current || this.screen!=='git') return
            this.closeWorkspace()
            this.saveDraft(this.draft ? this.draft+'\n'+value : value)
          },
          syncReviewBranch:this.reviewHandler(this.current,this.epoch),
          close:() => this.closeWorkspace(),backHandler:(callback:() => void) => { this.workspaceBack=callback }})
      } else if (this.screen === 'terminal' && this.workspaceProject && this.thread()) {
        Terminal({session:this.session,thread:this.thread()!,root:this.workspaceProject.workspaceRoot || '',
          onExit:() => this.closeWorkspace(),onPair:() => this.beginPairUpdate()})
      } else if (this.screen === 'usage') {
        Usage({registerBack:(fn?:() => void) => { this.usageBack = fn },session:this.session,initialLimits:providerLimitRows(this.studioProviders),onExit:() => this.closeWorkspace(),onPair:() => this.beginPairUpdate()})
      } else {
        // Keep the same workspace subtree alive when the inspector becomes a page.
        Row() {
          Column() {
        if (this.creating) {
          if (this.taskPicker) {
            TaskPicker({projects:this.projects,selectedId:this.newProjectId,studios:this.savedStudios,
              studioKey:this.session.workspaceKey || '',disabled:this.pending || this.busyAuth,
              onChoose:(id:string) => { this.selectTaskProject(id); this.taskPicker=false },
              onExit:() => { this.taskPicker=false },
              onAdd:() => { this.taskPicker=false; this.addMode='project'; this.loadTaskSources() },
              onSwitch:(key:string) => { this.authError=''; this.switchStudio(key) },
              pinned:this.pinnedKeys,error:this.authError,onPin:(key:string) => { this.pinStudio(key) },
              onPair:() => { this.linkFromStudios=true; this.beginPairUpdate() },
              onFiles:(id:string) => this.openWorkspace(id)})
          } else {
            this.newView()
          }
        } else {
          Stack({alignContent:Alignment.Start}) {
          Row() {
            if (this.wide) {
              Column() { if (!this.railExpanded) this.navigation() }.width(72).height('100%').backgroundColor(fill)
            }
            if (this.sidebarVisible() && (!this.wide || this.docked || !this.current)) {
              this.sidebar()
            }
            if (this.docked && this.sidebarVisible() && this.foldList) {
              Column().width(this.foldGap).height('100%').backgroundColor(fill)
            } else if (this.docked && this.sidebarVisible()) {
              Row() { Blank() }
                .width(10).margin({left:-5,right:-5}).zIndex(1).height('100%')
                .backgroundColor(Color.Transparent).justifyContent(FlexAlign.Center)
                .accessibilityText('拖动调整侧栏宽度')
                .gesture(PanGesture({ direction: PanDirection.Horizontal })
                  .onActionStart(() => { this.startWidth = this.paneWidth() })
                  .onActionUpdate((event: GestureEvent) => {
                    this.sidebarWidth = Math.max(220, Math.min(460,
                      Math.min(this.contentWidth() * 0.46, this.startWidth + event.offsetX)))
                  }).onActionEnd(() => this.saveSettings()))
            }
            if (this.current && (this.wide || !this.sidebarOpen)) {
              if (this.showCompanion() && this.thread()?.lineage?.sideChat) {
                this.companion()
              }
              Stack() {
                Column() { this.detail() }.height('100%').width('100%')
                  .visibility(this.modelPickerOpen ? Visibility.Hidden : Visibility.Visible)
                if (this.modelPickerOpen) this.modelPicker()
              }.layoutWeight(1).height('100%')
              if (this.showCompanion() && !this.thread()?.lineage?.sideChat) {
                this.companion()
              }
            } else if (this.wide) {
              Column({ space: 8 }) {
                Text('打开一个会话').fontColor(ink).fontSize(21).fontWeight(FontWeight.Medium)
                Text('从左侧选择会话，或新建一条。').fontSize(14).fontColor(grey)
              }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
            }
          }.height('100%').width('100%')
          if (this.wide && !this.docked && this.current && this.sidebarOpen) {
            Row() {
              Blank().width(72).height('100%').onClick(() => this.toggleSidebar())
              this.sidebar()
              Blank().layoutWeight(1).height('100%').backgroundColor('#55000000').onClick(() => this.toggleSidebar())
            }.width('100%').height('100%')
          }
          if (this.wide && this.railExpanded) {
            Row() {
              this.navigation()
              Blank().layoutWeight(1).height('100%').backgroundColor('#55000000').onClick(() => { this.railExpanded = false })
            }.width('100%').height('100%')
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
            .transition(TransitionEffect.opacity(0).combine(TransitionEffect.translate({y: 6}))
              .animation({duration: 200, curve: Curve.EaseOut}))
        }
        if (this.offline || this.feedback) {
          Row({ space: 8 }) {
            Text(this.offline || this.feedback || (this.refreshing ? '正在同步…' : '已连接'))
              .fontSize(12).fontColor(this.offline ? amber : grey).layoutWeight(1).maxLines(3)
            if (!this.creating) {
              Button(this.offline ? '重连' : '刷新').fontSize(12).fontColor(accent).height(38)
                .backgroundColor(Color.Transparent).enabled(!this.refreshing && !this.pending).onClick(() => this.sync())
            }
          }.width('100%').constraintSize({ minHeight: 30 }).padding({ left: 16, right: 8 }).backgroundColor(paper)
        }
          }.height('100%').layoutWeight(1)
            .visibility((this.screen === 'workspace' || this.screen==='preview') && !this.filePanel() ? Visibility.None : Visibility.Visible)
          if (this.screen === 'preview' && this.current) {
            Column() {
              ThreadPreview({session:this.session,threadId:this.current,mode:this.previewMode,active:this.active,initialUrl:this.linkedPreviewUrl,
                inPanel:this.filePanel(),expandable:androidInspectorWidth(this.viewportWidth,this.wide)>0,
                resize:()=>{this.previewExpanded=!this.previewExpanded},
                onExit:() => this.closeWorkspace(),backHandler:(callback?:()=>void) => {this.previewBack=callback}})
            }.width(this.filePanel()?androidInspectorWidth(this.viewportWidth,this.wide):'100%').height('100%')
          } else if (this.screen === 'workspace' && this.workspaceProject) {
            Column() {
              Workspace({sourceThread:this.thread()?.projectId===this.workspaceProject.id ? this.current : '',projects:this.projects,aggregateSources:this.allProjectSources,initialPath:this.linkedDocument,backHandler:(callback: () => void) => { this.workspaceBack = callback },
                onTab:(mode: string) => this.rememberProjectTab(mode),project:this.workspaceProject,session:this.session,initialMode:this.workspaceMode,
                pullRequests:this.environment?.capabilities?.pullRequests === true,
                issues:this.environment?.capabilities?.issues === true,onPair:() => this.beginPairUpdate(),onExit:() => this.closeWorkspace()})
            }.width(this.filePanel() ? androidInspectorWidth(this.viewportWidth,this.wide) : '100%').height('100%')
          }
        }.width('100%').height('100%')
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(paper)
      .padding({left:this.safeLeft,right:this.safeRight,top:this.safeTop,bottom:this.safeBottom})
      .onAreaChange((old: Area, current: Area) => {
        this.rootWidth = Number(current.width)
        this.rootHeight = Number(current.height)
        this.rootX = Number(current.globalPosition.x) || 0
        this.rootY = Number(current.globalPosition.y) || 0
        this.measureWorkspace()
      })
  }
}
