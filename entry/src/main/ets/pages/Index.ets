import { scanBarcode } from '@kit.ScanKit'
import { util } from '@kit.ArkTS'
import { common, ConfigurationConstant } from '@kit.AbilityKit'
import { KeyboardAvoidMode } from '@kit.ArkUI'
import { preferences } from '@kit.ArkData'
import { busy, createThread, label, Folder, McpGateway, McpServer, Message, Model, pairing, Project, projectCreate, rank, sendText, Session, Thread, visible } from '../Wire'
import { choose, Photo } from '../Photo'
import { uploadPhoto, addProject, dispatch, fetchFeed, fetchFolders, fetchMcp, fetchShell, forget, login, remember, restore } from '../Studio'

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
  @State screen: string = 'loading'
  @State link: string = ''
  @State origin: string = ''
  @State authError: string = ''
  @State busyAuth: boolean = false
  @State wide: boolean = false
  @State projects: Project[] = []
  @State threads: Thread[] = []
  @State search: string = ''
  @State filterId: string = ''
  @State current: string = ''
  @State lines: Message[] = []
  @State draft: string = ''
  @State offline: string = ''
  @State feedback: string = ''
  @State pending: boolean = false
  @State loaded: boolean = false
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
  @State mcpError: string = ''
  private prefs: preferences.Preferences | undefined = undefined
  private startWidth: number = 324
  @State listScope: number = 0
  @State newProjectId: string = ''
  @State settledExpanded: boolean = true
  @State title: string = ''
  @State selectedModel: number = 0
  @State alertId: string = ''
  @State alertText: string = ''
  @State newest: boolean = true
  @State refreshing: boolean = false
  @State photoUri: string = ''
  private photos: Map<string,Photo> = new Map()
  private session: Session = {origin:'',token:''}
  private active: boolean = true
  private epoch: number = 0
  private timer: number = -1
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
  onPageHide(): void { this.active = false; clearTimeout(this.timer) }
  onPageShow(): void {
    this.active = true
    if (this.screen === 'desk') this.sync()
  }
  aboutToDisappear(): void { this.onPageHide(); this.epoch++ }
  onBackPress(): boolean {
    if (this.pending || this.busyAuth) return true
    if (this.screen === 'pair' && this.updatingPair) { this.cancelPairUpdate(); return true }
    if (this.creating) { this.closeNew(); return true }
    if (this.screen === 'settings') { this.screen = 'desk'; this.sync(); return true }
    if (this.current && !this.wide && !this.sidebarOpen) { this.sidebarOpen = true; return true }
    return false
  }
  async start(): Promise<void> {
    try {
      const s = await restore()
      if (s) { this.enter(s); return }
    } catch (e) { this.authError = (e as Error).message }
    this.screen = 'pair'
  }
  enter(s: Session): void {
    this.session = s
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
      const sameStudio = this.origin === s.origin
      try { await remember(s) } catch (e) { this.feedback = '设备无法保存配对，本次仅在内存中使用' }
      if (wasUpdating && !sameStudio) {
        this.drafts.clear(); this.photos.clear(); this.positions.clear()
        this.current = ''; this.draft = ''; this.photoUri = ''; this.lines = []
        this.projects = []; this.threads = []; this.filterId = ''; this.newProjectId = ''
        this.mcp = undefined; this.sidebarOpen = true
      }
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
    try { await forget() } catch(e) { this.authError = (e as Error).message; return }
    this.alertId = this.alertText = ''
    this.drafts.clear()
    this.photos.clear()
    this.photoUri = ''
    this.positions.clear()
    this.session = {origin:'',token:''}
    this.origin = this.draft = this.current = this.filterId = this.search = this.title = ''
    this.authError = this.feedback = this.offline = ''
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
    return known.length ? known : [{ instanceId: 'codex', model: 'gpt-5.4' }]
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
    if (this.current) this.drafts.set(this.current,this.draft)
    this.current = id
    this.photoUri = this.photos.get(id)?.uri || ''
    this.draft = this.drafts.get(id) || ''
    this.feedback = ''
    this.lines = []
    this.loaded = false
    this.limited = false
    this.allHistory = false
    this.version = ''
    this.newest = true
    this.sync()
  }
  async sync(force: boolean = true): Promise<void> {
    if (!this.active || this.screen !== 'desk' || !this.session.token) return
    clearTimeout(this.timer)
    const run = ++this.epoch
    const id = this.current
    this.refreshing = true
    try {
      const shell = await fetchShell(this.session)
      if (run !== this.epoch) return
      this.projects = shell.projects.filter((p: Project) => !p.archivedAt)
      const previous = new Map<string,Thread>()
      this.threads.forEach((old: Thread) => previous.set(old.id,old))
      const changed = shell.threads.find((next: Thread) => {
        const old = previous.get(next.id)
        return !!old && next.id !== id && !next.archivedAt && !next.deletedAt &&
          ((busy(old) && !busy(next)) || (rank(old) !== 0 && rank(next) === 0))
      })
      if (changed) {
        this.alertId = changed.id
        this.alertText = label(changed)+' · '+changed.title
      }
      this.threads = shell.threads
      const t = this.thread()
      if (id && (!t || t.deletedAt || t.archivedAt)) {
        if (this.pending) return
        this.open('')
        this.feedback = '会话已归档或移除，请选择其他会话'
        return
      }
      if (t && (force || !this.loaded || t.updatedAt !== this.version || busy(t))) {
        const data = await fetchFeed(this.session,id,this.allHistory)
        if (run !== this.epoch) return
        const initial = !this.loaded
        const follow = this.newest
        this.lines = data.lines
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
    } catch (e) {
      if (run !== this.epoch) return
      this.retries++
      this.offline = (e as Error).message || '连接异常，稍后自动重试'
      if (this.allHistory) { this.allHistory = false; this.feedback = '完整记录未能载入，保留最近消息' }
    } finally {
      if (run === this.epoch) {
        this.refreshing = false
        const focused = this.thread()
        const delay = this.retries ? Math.min(30000, 3000*Math.pow(2, Math.min(4,this.retries-1))) :
          (focused && busy(focused) ? 3500 : 12000)
        if (this.active && this.screen === 'desk') this.timer = setTimeout(() => this.sync(false),delay)
      }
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
    this.draft = this.draft ? this.draft + '\n' + text : text
    this.feedback = ''
  }
  @Builder
  actions() {
    Menu() {
      MenuItem({content:'从相册添加图片'}).onClick(() => this.pick())
      MenuItem({content:'打开系统输入法设置'}).onClick(() => this.chooseKeyboard())
      MenuItem({content:'询问进度'}).onClick(() => this.insert('目前进展如何？有哪些问题需要我决定？'))
      MenuItem({content:'继续工作'}).onClick(() => this.insert('请在原有授权范围内继续，完成后告诉我结果。'))
      MenuItem({content:'核对结果'}).onClick(() => this.insert('请复核刚才的结果，列出实测证据和没有验证的部分。'))
    }
  }
  async pick(): Promise<void> {
    const id = this.current
    try {
      const picture = await choose()
      if (picture && id === this.current) {
        this.photos.set(id,picture)
        this.photoUri = picture.uri
        this.feedback = '图片将在发送时上传'
      }
    } catch (e) {
      const msg = (e as Error).message
      this.feedback = msg.startsWith('请') ? msg : '无法读取图片，请重新选择'
    }
  }
  async send(): Promise<void> {
    const t = this.thread()
    if (!t || !this.canSend()) return
    this.pending = true
    this.feedback = ''
    this.getUIContext().getFocusController().clearFocus()
    const cmd = sendText(t.id, util.generateRandomUUID(), util.generateRandomUUID(), this.draft, t.activeRunId || '')
    try {
      const photo = this.photos.get(t.id)
      if (photo) {
        this.feedback = '正在上传图片…'
        cmd.attachments = [await uploadPhoto(this.session,photo.info,photo.bytes)]
      }
      await dispatch(this.session, cmd)
      this.photos.delete(t.id)
      this.photoUri = ''
      this.drafts.delete(t.id)
      this.draft = ''
      this.newest = true
      this.positions.delete(t.id)
      this.feedback = 'Studio 已收到指令'
    } catch (e) { this.feedback = (e as Error).message }
    finally { this.pending = false; this.sync() }
  }
  canSend(): boolean {
    const t = this.thread()
    return !!t && !this.pending && !this.offline && this.loaded && !!this.draft.trim() && rank(t) !== 0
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
    try { this.mcp = await fetchMcp(this.session) }
    catch (e) { this.mcp = undefined; this.mcpError = (e as Error).message }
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
          Text('Studio').fontSize(13).fontWeight(FontWeight.Medium).fontColor(grey).margin({ top: 8 })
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
            Text(this.offline || this.origin).fontSize(13).fontColor(grey).copyOption(CopyOptions.InApp)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(13).backgroundColor(fill).borderRadius(12)
          this.settingLink('打开 T3 Code 网页工作台', '完整查看 Studio 的会话与设置', () => this.openOfficial())
          this.settingLink('更新连接', '扫描现有或新的 Studio cpolar 配对码', () => this.beginPairUpdate())
          Button('解除本机配对').width('100%').height(44).backgroundColor(fill).fontColor(amber).onClick(() => {
            this.getUIContext().showAlertDialog({
              title: '解除配对？', message: '将删除这台手机的配对记录和未发送草稿。',
              primaryButton: { value: '取消', action: () => {} },
              secondaryButton: { value: '解除', action: () => { this.disconnect() } }
            })
          })
          if (this.authError || this.feedback) { Text(this.authError || this.feedback).fontColor(amber) }
          Text('T3 Pocket 0.1.6').fontSize(12).fontColor(grey)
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
        Text(this.filterId ? (t.latestVisibleMessage?.text || label(t)) :
          this.projectName(t.projectId) + (rank(t) < 2 ? ' · ' + label(t) : ''))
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
        this.icon('⚙', '设置', () => { this.screen = 'settings'; this.feedback = ''; this.epoch++; clearTimeout(this.timer) }, !this.pending)
        this.icon('＋', '新建会话或添加项目', () => this.startNew(), !this.pending)
      }.width('100%').padding({ left: 6, right: 0, top: 8, bottom: 6 })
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
  bubble(m: Message) {
    Column({ space: 5 }) {
      if (m.streaming) { Text('正在回复…').fontSize(12).fontColor(accent) }
      if (m.attachments?.length) {
        Text(m.attachments?.length + ' 个附件').fontSize(12).fontColor(grey)
      }
      Text(m.text || '〔附件〕').fontSize(16).lineHeight(25).fontColor(ink).copyOption(CopyOptions.LocalDevice)
    }.alignItems(HorizontalAlign.Start).constraintSize({ maxWidth: m.type === 'user_message' ? '86%' : '100%' })
      .padding(m.type === 'user_message' ? 13 : 0).borderRadius(15)
      .backgroundColor(m.type === 'user_message' ? fill : Color.Transparent)
  }

  @Builder
  composer() {
    Column({ space: 1 }) {
      if (this.photoUri) {
        Row({ space: 10 }) {
          Image(this.photoUri).width(44).height(44).borderRadius(8).objectFit(ImageFit.Cover)
          Text('图片').fontSize(13).fontColor(grey).layoutWeight(1)
          this.icon('×', '移除图片', () => {
            this.photos.delete(this.current)
            this.photoUri = ''
            this.feedback = ''
          }, !this.pending)
        }.width('100%').padding({ left: 10, right: 4, top: 4 })
      }
      TextArea({ placeholder: '给 Studio 发消息…', text: this.draft }).fontSize(16).fontColor(ink).placeholderColor(grey)
        .backgroundColor(Color.Transparent).width('100%')
        .constraintSize({ minHeight: 46, maxHeight: 124 }).enableKeyboardOnFocus(true).enabled(!this.pending)
        .onChange((value: string) => { if (this.draft !== value) this.feedback = ''; this.draft = value })
      Row({ space: 5 }) {
        Button('＋', { type: ButtonType.Normal }).fontSize(22).width(44).height(44).padding(0)
          .borderRadius(12).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText('添加图片或常用指令').enabled(!this.pending).bindMenu(this.actions)
        Text(this.thread()?.modelSelection?.model || 'Studio').layoutWeight(1)
          .fontColor(grey).fontSize(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.pending) {
          LoadingProgress().width(24).height(24).margin({ right: 10 }).color(accent)
        } else if (this.thread() && busy(this.thread()!)) {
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
  detail() {
    Column() {
      Row({ space: 3 }) {
        this.icon('☰', this.sidebarVisible() ? '收起侧栏' : '展开侧栏',
          () => this.toggleSidebar(), !this.pending)
        Column({ space: 3 }) {
          Text(this.thread()?.title || '正在打开…').fontSize(17).fontWeight(FontWeight.Bold).fontColor(ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(this.projectName(this.thread()?.projectId || '') +
            (this.thread() ? ' · ' + label(this.thread()!) : ''))
            .fontSize(12).fontColor(grey).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding({ left: this.wide ? 12 : 2 })
        this.icon('↗', '打开 T3 Code 网页工作台', () => this.openOfficial())
      }.width('100%').padding({ left: 6, right: 7, top: 5, bottom: 5 })
      Divider().color(line)
      if (this.thread() && rank(this.thread()!) === 0) {
        Row({ space: 8 }) {
          Text('这条会话需要你处理').fontColor(amber).fontSize(13).layoutWeight(1)
          Button('打开工作台 ↗').height(36).fontSize(12).fontColor(accent).backgroundColor(selected)
            .onClick(() => this.openOfficial())
        }.width('100%').padding({ left: 15, right: 12, top: 4 })
      }
      if (this.thread()?.lastError) {
        Text(this.thread()?.lastError || '').fontColor(amber).fontSize(13).maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').padding(12)
      }
      if (this.limited) {
        Button('加载更早消息').height(37).backgroundColor(Color.Transparent).fontColor(accent).fontSize(13)
          .onClick(() => { this.allHistory = true; this.sync() })
      }
      if (this.lines.length) {
        List({ space: 20, scroller: this.scroll }) {
          ForEach(this.lines, (m: Message) => {
            ListItem() {
              Row() { this.bubble(m) }.width('100%')
                .justifyContent(m.type === 'user_message' ? FlexAlign.End : FlexAlign.Start)
            }
          }, (m: Message) => m.messageId + '-' + m.text.length + '-' + m.streaming + '-' + m.text.slice(-24))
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
