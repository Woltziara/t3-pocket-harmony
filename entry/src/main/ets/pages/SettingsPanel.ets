import { i18n } from '@kit.LocalizationKit'
import { describe, sessionPermissions } from '../Studio'
import { appLocales, languageLabels, supportedLocale, languageLabel } from '../SettingsLocale'
import { SettingsStudioPage } from './SettingsStudios'
import { SettingsConnections } from './SettingsConnections'
import { SettingsDiscoveryView } from './SettingsDiscoveryView'
import { discoverySection } from '../SettingsDiscovery'
import { SettingsTaskEditor } from './SettingsTaskEditor'
import { Session, Project, Thread, Environment } from '../Wire'
import { preferences } from '@kit.ArkData'
import { SettingsEntry, settingsEntries, settingsTitle, settingsResults, threadCacheKeys, navigationOrder, toggleTab, hiddenTabs, moveTab, preferenceTabs, navigationEditable, projectScopes } from '../SettingsIndex'

const ink = $r('app.color.ui_text')
const accent = $r('app.color.ui_accent')
const grey = $r('app.color.ui_muted')
const paper = $r('app.color.ui_canvas')
const fill = $r('app.color.ui_fill')
const line = $r('app.color.ui_line')

// Keep in sync with licenses/T3-Code-MIT.txt, the notice distributed with this port.
const t3Notice = `MIT License

Copyright (c) 2026 T3 Tools Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.`

@Component
export struct SettingsPanel {
  @Prop @Watch('resetDiagnostics') session: Session = { origin:'', token:'' }
  @Prop environment: Environment | undefined = undefined
  @Prop online: boolean = false
  @Prop projects: Project[] = []
  @Prop threads: Thread[] = []
  retryConnection: () => void = () => {}
  onStudiosChanged: () => void = () => {}
  onChooseStudio: (key: string) => void = () => {}
  onPairStudio: (url: string,id: string) => void = () => {}
  @State selectedStudioKey: string = ''
  onLanguage: (locale: string) => void = () => {}
  onTaskBack: (action?: () => void) => void = () => {}
  @Link page: string
  @Prop projectGrouping: string = 'repository'
  onGrouping: (mode: string) => void = () => {}
  @Link grouped: boolean
  @Link sendOnEnter: boolean
  @Link openAtLast: boolean
  @Link followUpMode: string
  @Link showDiffFiles: boolean
  @Link rowHeight: number
  @Link wrapTitles: boolean
  @Link navigationConfig: string
  @BuilderParam content: (section: string) => void
  close: () => void = () => {}
  save: () => void = () => {}
  prefs: preferences.Preferences | undefined = undefined
  @State query: string = ''
  private taskBack?: () => void
  @State workspaceCount: number = 0
  @State cacheBytes: number = 0
  @State workspaceBytes: number = 0
  @State cacheCount: number = 0
  @State cacheStatus: string = ''
  @State clearing: boolean = false

  @State languagePref: string = 'system'
  @State systemLanguage: string = 'zh'
  @State languageStatus: string = ''
  @State labsAccepted: boolean = false
  @State languageBusy: boolean = false
  @State probing: boolean = false
  @State connectionStatus: string = ''
  @State connectionDetail: string = ''
  private attempt: number = 0

  aboutToAppear(): void {
    try {
      const system = supportedLocale(i18n.System.getSystemLanguage())
      this.systemLanguage = system === 'system' ? 'en' : system
      this.labsAccepted = Boolean(this.prefs?.getSync('labsWarningAccepted',false))
      this.languagePref = supportedLocale(String(this.prefs?.getSync('uiLanguage','system') ?? 'system'))
    } catch (e) { this.languageStatus = '读取语言偏好失败' }
  }

  aboutToDisappear(): void { this.attempt++ }

  lang(): string {
    return this.languagePref === 'system' ? this.systemLanguage : this.languagePref
  }

  localized(path: string, fallback: string): string {
    return languageLabel(this.lang(),path,fallback)
  }

  async dismissLabs(): Promise<void> {
    const prefs = this.prefs
    if (!prefs || this.labsAccepted) return
    try {
      prefs.putSync('labsWarningAccepted',true)
      await prefs.flush()
      this.labsAccepted = true
    } catch (e) {
      try { prefs.putSync('labsWarningAccepted',false) } catch (e) {}
    }
  }

  async selectLanguage(code: string): Promise<void> {
    if (this.languageBusy || !this.prefs || this.languagePref === code) return
    const saved = this.languagePref
    const prefs = this.prefs
    this.languageBusy = true
    this.languageStatus = ''
    try {
      prefs.putSync('uiLanguage', code)
      await prefs.flush()
    } catch (e) {
      this.languagePref = saved
      try { prefs.putSync('uiLanguage', saved) } catch (e) {}
      this.languageStatus = '未能保存语言，请重试'
      return
    } finally { this.languageBusy = false }
    this.languagePref = code
    this.query = ''
    this.onLanguage(this.lang())
    try {
      this.getUIContext().getPromptAction().showToast({message:this.localized('general/language','语言') + ' · ' +
        (code === 'system' ? this.localized('system','跟随系统') : languageLabels[appLocales.indexOf(code)])})
    } catch (e) {}
  }

  @Builder
  languageList() {
    Column({space:7}) {
      this.option(this.localized('system','跟随系统'), this.languagePref === 'system', () => {
        this.selectLanguage('system')
      })
      ForEach(appLocales, (locale: string, index: number) => {
        this.option(languageLabels[index], this.languagePref === locale, () => { this.selectLanguage(locale) })
      }, (locale: string) => locale)
    }.width('100%').enabled(!this.languageBusy && !!this.prefs)
    if (this.languageStatus) { Text(this.languageStatus).fontColor(grey).fontSize(14) }
  }

  resetDiagnostics(): void {
    this.attempt++
    this.probing = false
    this.connectionStatus = ''
    this.connectionDetail = ''
  }

  async inspectEnvironment(): Promise<void> {
    if (this.probing || !this.session.origin) return
    const session = this.session
    const request = ++this.attempt
    const started = Date.now()
    this.probing = true
    this.connectionStatus = '正在核对 Studio 身份与权限…'
    this.connectionDetail = ''
    try {
      const env = await describe(session)
      if (request !== this.attempt || session.workspaceKey !== this.session.workspaceKey) return
      this.connectionDetail = '版本 · ' + (env.serverVersion || '未知') + ' · 协议 ' + env.orchestrationProtocolVersion
      const scopes = await sessionPermissions(session)
      if (request !== this.attempt || session.workspaceKey !== this.session.workspaceKey) return
      this.connectionStatus = '身份已核对 · ' + (Date.now() - started) + ' ms'
      this.connectionDetail += '\n会话读取 · ' + (scopes.includes('orchestration:read') ? '允许' : '未授权') +
        '\n会话操作 · ' + (scopes.includes('orchestration:operate') ? '允许' : '未授权')
      if (!this.online) this.retryConnection()
    } catch (e) {
      if (request === this.attempt) {
        this.connectionStatus = this.connectionDetail ? '已连接，无法确认配对权限' : '未能确认 Studio 身份'
      }
    } finally {
      if (request === this.attempt) this.probing = false
    }
  }

  @Builder
  connectionDetails() {
    Text(this.environment?.label || '当前环境').fontSize(17).fontColor(ink).fontWeight(FontWeight.Medium)
    Text(this.connectionStatus || (this.online ? '已连接' : '未连接')).fontColor(grey).fontSize(15)
    if (this.connectionDetail) {
      Text(this.connectionDetail).fontColor(ink).fontSize(14).lineHeight(22).copyOption(CopyOptions.InApp)
    }
    if (!this.online || this.connectionStatus.includes('未能确认') || this.connectionStatus.includes('无法确认')) {
      Text('先检查 Studio 正在运行、cpolar 隧道转发到正确环境，再检查当前设备的网络和配对状态。')
        .fontSize(14).lineHeight(21).fontColor(grey)
    }
    Button(this.probing ? '检查中…' : '重新检查连接').enabled(!this.probing && !!this.session.origin)
      .onClick(() => this.inspectEnvironment())
  }

  back(): void {
    if (this.page === 'scheduled' && this.taskBack) { this.taskBack(); return }
    if (this.page) this.page = this.page.split('/').slice(0,-1).join('/')
    else this.close()
  }

  activeCache(keys: string[]): string[] {
    if (!this.session?.workspaceKey) return []
    const prefix = 'cached:draft:' + encodeURIComponent(this.session.workspaceKey) + ':'
    return keys.filter((key: string) => key.startsWith(prefix) && key.length > prefix.length)
  }

  payloadBytes(values: Record<string, Object>, keys: string[]): number {
    let sum = 0
    for (const key of keys) {
      const value = values[key]
      if (typeof value === 'string') sum += encodeURIComponent(value).replace(/%[0-9A-Fa-f]{2}/g, 'x').length
    }
    return sum
  }

  displaySize(n: number): string {
    if (n < 1024) return n + ' B'
    if (n < 1048576) return (n / 1024).toFixed(1) + ' KiB'
    return (n / 1048576).toFixed(1) + ' MiB'
  }

  inspectCache(): void {
    try {
      if (!this.prefs) throw new Error('unavailable')
      const values = this.prefs.getAllSync() as Record<string, Object>
      const keys = threadCacheKeys(Object.keys(values))
      const current = this.activeCache(keys)
      this.cacheCount = keys.length
      this.workspaceCount = current.length
      this.cacheBytes = this.payloadBytes(values,keys)
      this.workspaceBytes = this.payloadBytes(values,current)
      this.cacheStatus = ''
    } catch (e) {
      this.cacheCount = 0
      this.workspaceCount = 0
      this.cacheBytes = 0
      this.workspaceBytes = 0
      this.cacheStatus = '无法读取本机缓存，请重试'
    }
  }

  async clearCache(keys: string[]): Promise<void> {
    const prefs = this.prefs
    if (!prefs || this.clearing) return
    this.clearing = true
    try {
      for (const key of threadCacheKeys(keys)) prefs.deleteSync(key)
      await prefs.flush()
      this.inspectCache()
      if (!this.cacheStatus) this.cacheStatus = '已清除所选离线会话缓存'
    } catch (e) {
      this.inspectCache()
      this.cacheStatus = '缓存清理未完成，请重试'
    } finally {
      this.clearing = false
    }
  }

  confirmClear(active: boolean = false): void {
    if (!this.prefs || this.clearing) return
    try {
      const all = threadCacheKeys(Object.keys(this.prefs.getAllSync()))
      const keys = active ? this.activeCache(all) : all
      if (!keys.length) { this.inspectCache(); return }
      this.getUIContext().showAlertDialog({
        title: active ? '清除当前环境的离线摘要？' : '清除全部离线会话缓存？',
        message: (active ? '当前环境' : '全部环境') + '的 ' + keys.length + ' 条会话摘要将被移除。草稿、待发消息、配对信息和偏好将保留。',
        primaryButton: { value: '取消', action: () => {} },
        secondaryButton: { value: '清除缓存', action: () => { this.clearCache(keys) } }
      })
    } catch (e) {
      this.cacheStatus = '无法读取本机缓存，请重试'
    }
  }

  @Builder
  option(label: string, checked: boolean, action: () => void) {
    Row() {
      Text(label).fontSize(16).fontColor(ink).layoutWeight(1)
      if (checked) { Text('✓').fontSize(18).fontColor(accent) }
    }.width('100%').constraintSize({ minHeight: 48 }).padding(13).backgroundColor(fill)
      .borderRadius(12).accessibilityText(label + (checked ? '，已选择' : '')).onClick(action)
  }

  results(page: string): SettingsEntry[] {
    const q = this.query.trim().toLowerCase()
    if (page === 'environments/detail') return []
    if (page === 'project-grouping') return settingsResults('general',this.query)
    if (page || !q) return settingsResults(page, this.query)
    const rows = settingsResults('',this.query)
    return settingsEntries.filter((entry: SettingsEntry) => rows.includes(entry) ||
      this.localized(entry.path,entry.title).toLowerCase().includes(q))
  }

  @Builder
  list() {
    if (!this.page) {
      TextInput({ text: this.query, placeholder: this.localized('search','搜索设置') })
        .width('100%').height(44).backgroundColor(fill).fontColor(ink)
        .showUnderline(false).cancelButton({ style: CancelButtonStyle.INPUT })
        .onChange((value: string) => { this.query = value })
    }
    if (!this.page && !this.results('').length) {
      Text(this.localized('empty','没有匹配的设置')).fontSize(15).fontColor(grey).padding(12)
    }
    ForEach(this.results(this.page), (entry: SettingsEntry) => {
      Row() {
        Text(this.localized(entry.path,entry.title)).layoutWeight(1).fontSize(16).fontColor(ink)
        Text('›').fontSize(21).fontColor(grey)
      }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(fill).borderRadius(12).onClick(() => {
          if (entry.path === 'about/storage') this.inspectCache()
          if (entry.path.startsWith('environments/detail')) this.selectedStudioKey = this.session.workspaceKey || ''
          this.page = entry.path
        })
    }, (entry: SettingsEntry) => this.lang() + ':' + entry.path)
  }

  selectProjectGrouping(mode: string): void {
    if (!this.prefs || this.projectGrouping === mode) return
    this.projectGrouping = mode
    this.onGrouping(mode)
    this.save()
  }

  tabTitle(tab: string): string {
    if (tab === 'threads') return this.localized('nav-chat','聊天')
    if (tab === 'issues') return this.localized('nav-issues','问题')
    if (tab === 'pullRequests') return this.localized('nav-pr','PR')
    return this.localized('nav-usage','用量')
  }

  @Builder
  navigationEditor() {
    Text('问题和 PR 共用一个位置，优先显示上次打开的可用入口。设置始终在最后。')
      .fontSize(13).fontColor(grey).lineHeight(19)
    ForEach(preferenceTabs(this.navigationConfig), (tab: string, index: number) => {
      Row({space: 5}) {
        Column({space: 3}) {
          Text(this.tabTitle(tab)).fontSize(16).fontColor(ink)
          Text(hiddenTabs(this.navigationConfig).includes(tab) ? this.localized('hidden','已隐藏') : this.localized('enabled','已启用'))
            .fontSize(12).fontColor(grey)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (tab !== 'threads') {
          Button(hiddenTabs(this.navigationConfig).includes(tab) ? this.localized('show','显示') : this.localized('hide','隐藏'))
            .fontSize(14).fontColor(accent).backgroundColor(paper).height(44)
            .accessibilityText((hiddenTabs(this.navigationConfig).includes(tab) ? this.localized('show','显示') : this.localized('hide','隐藏')) + this.tabTitle(tab))
            .enabled(!!this.prefs).onClick(() => {
              this.navigationConfig = toggleTab(this.navigationConfig, tab)
              this.save()
            })
        }
        if (navigationEditable()) {
          Button('↑').fontSize(18).width(44).height(44).padding(0).fontColor(ink).backgroundColor(paper)
            .accessibilityText(this.localized('move-up','上移') + this.tabTitle(tab)).enabled(!!this.prefs && index > 0)
            .onClick(() => {
              this.navigationConfig = moveTab(this.navigationConfig, tab, -1)
              this.save()
            })
          Button('↓').fontSize(18).width(44).height(44).padding(0).fontColor(ink).backgroundColor(paper)
            .accessibilityText(this.localized('move-down','下移') + this.tabTitle(tab)).enabled(!!this.prefs && index < navigationOrder(this.navigationConfig).length - 1)
            .onClick(() => {
              this.navigationConfig = moveTab(this.navigationConfig, tab, 1)
              this.save()
            })
        }
      }.width('100%').padding(10).backgroundColor(fill).borderRadius(12)
    }, (tab: string, index: number) => tab + ':' + index)
    Button(this.localized('reset-tabs','重置导航标签')).fontColor(accent).backgroundColor(fill).enabled(!!this.prefs)
      .onClick(() => { this.navigationConfig = ''; this.save() })
  }

  @State projectFilter: string = ''
  @State projectDetails: string = ''

  projectThreads(id: string): Thread[] {
    return this.threads.filter((t: Thread) => t.projectId === id && !t.deletedAt && !t.archivedAt)
  }

  @Builder
  projectList() {
    TextInput({text:this.projectFilter, placeholder:'搜索项目或目录'})
      .fontColor(ink).backgroundColor(fill).onChange((q: string) => { this.projectFilter = q })
    if (!this.projects.some((p: Project) => !p.archivedAt)) {
      Text('当前环境没有项目').fontColor(grey)
    }
    ForEach(this.projects.filter((p: Project) => !p.archivedAt && (p.title + ' ' + (p.workspaceRoot || ''))
      .toLowerCase().includes(this.projectFilter.trim().toLowerCase())), (project: Project) => {
      Column({space:7}) {
        Row({space:9}) {
          Text(project.title).fontSize(16).fontColor(ink).layoutWeight(1)
          Button(this.projectDetails === project.id ? '收起' : '详情').fontSize(14).fontColor(accent)
            .backgroundColor(paper).onClick(() => { this.projectDetails = this.projectDetails === project.id ? '' : project.id })
        }.width('100%')
        if (this.projectDetails === project.id) {
          Text(project.workspaceRoot || '项目未设置目录').fontColor(grey).fontSize(14).copyOption(CopyOptions.InApp)
          Text('默认模型 · ' + (project.defaultModelSelection?.model || this.localized('automatic','自动'))).fontColor(ink).fontSize(14)
          Text('已载入的会话 · ' + this.projectThreads(project.id).length).fontColor(grey).fontSize(14)
          ForEach(this.projectThreads(project.id), (thread: Thread) => {
            Text(thread.title).fontSize(14).fontColor(ink).copyOption(CopyOptions.InApp).lineHeight(20)
          }, (thread: Thread) => thread.id + ':' + thread.title)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(fill).padding(12).borderRadius(12)
    }, (p: Project) => p.id + ':' + p.title + ':' + p.workspaceRoot)
  }

  @Builder
  detail() {
    if (this.page === 'general/language') {
      this.languageList()
    } else if (this.page === 'environments/detail' || this.page === 'environments/detail/route') {
      SettingsStudioPage({session:this.session, section:this.page, selectedKey:$selectedStudioKey, prefs:this.prefs,
        changed:this.onStudiosChanged,choose:this.onChooseStudio,pair:this.onPairStudio,reconnect:this.retryConnection,
        open:(key: string,destination: string) => { this.selectedStudioKey = key; this.page = destination }})
    } else if (this.page === 'environments/status') {
      this.connectionDetails()
    } else if (this.page === 'environments/routing' || this.page === 'access/pair' || this.page === 'environments/linked/add') {
      ForEach([this.page], (section: string) => {
        SettingsConnections({section:section,session:this.session,online:this.online,prefs:this.prefs,projects:this.projects,
          onLinked:() => { this.page = 'environments/linked' }})
      }, (section: string) => section)
    } else if (discoverySection(this.page)) {
      if (this.page === 'labs' && !this.labsAccepted) {
        Text(this.localized('labs-intro','以下为实验功能，可能随时变更或下线。')).fontColor(ink).fontSize(15)
        Button(this.localized('dismiss','知道了')).enabled(!!this.prefs).onClick(() => this.dismissLabs())
      }
      ForEach([this.page], (section: string) => {
        SettingsDiscoveryView({section:section, session:this.session, online:this.online, projects:this.projects})
      }, (section: string) => section)
    } else if (this.page === 'scheduled') {
      SettingsTaskEditor({
        locale:this.lang(), page: $page, session:this.session, projects:this.projects, threads:this.threads,
        online:this.online, onBack: (callback?: () => void) => { this.taskBack = callback; this.onTaskBack(callback) }
      })
    } else if (this.page === 'chat') {
      Text('代理运行时').fontColor(grey).fontSize(14)
      this.option('排队，当前轮结束后发送', this.followUpMode === 'queue', () => {
        this.followUpMode = 'queue'
        this.save()
      })
      this.option('引导，立即补充当前任务', this.followUpMode === 'steer', () => {
        this.followUpMode = 'steer'
        this.save()
      })
      Text('不支持引导的运行会自动排队。长按发送键可以临时切换。')
        .fontColor(grey).fontSize(13).lineHeight(19)
      Text(this.localized('opening','打开会话')).fontColor(grey).fontSize(14)
      this.option(this.localized('last-message','从我的上一条消息开始'), this.openAtLast, () => { this.openAtLast = true; this.save() })
      this.option('跳到最新消息', !this.openAtLast, () => { this.openAtLast = false; this.save() })
    } else if (this.page === 'diffs') {
      Text('会话中的文件差异').fontColor(grey).fontSize(14)
      this.option('默认折叠', !this.showDiffFiles, () => { this.showDiffFiles = false; this.save() })
      this.option('默认展开', this.showDiffFiles, () => { this.showDiffFiles = true; this.save() })
    } else if (this.page === 'keyboard') {
      Text(this.localized('return-key','会话输入框 · 回车键')).fontColor(grey).fontSize(14)
      this.option(this.localized('line-break','换行'), !this.sendOnEnter, () => { this.sendOnEnter = false; this.save() })
      this.option(this.localized('send-message','发送消息'), this.sendOnEnter, () => { this.sendOnEnter = true; this.save() })
      this.content('keyboard')
    } else if (this.page === 'navigation') {
      this.navigationEditor()
    } else if (this.page === 'general' || this.page === 'project-grouping') {
      Text('项目分组').fontSize(14).fontColor(grey)
      this.option('按仓库分组', this.projectGrouping === 'repository', () => this.selectProjectGrouping('repository'))
      this.option('按仓库内路径分组', this.projectGrouping === 'repository_path', () => this.selectProjectGrouping('repository_path'))
      this.option('各工作区独立显示', this.projectGrouping === 'separate', () => this.selectProjectGrouping('separate'))
      Text('会话筛选 · ' + projectScopes(this.projects,this.projectGrouping).length + ' 个项目组')
        .fontSize(13).fontColor(grey)

      Text(this.localized('threads-list','会话列表')).fontSize(14).fontColor(grey)
      this.option('按会话组显示', this.grouped, () => { this.grouped = true; this.save() })
      this.option('平铺会话', !this.grouped, () => { this.grouped = false; this.save() })
    } else if (this.page === 'rows' || this.page === 'appearance/rows') {
      Text(this.localized('preview','预览')).fontSize(14).fontColor(grey)
      Row({space: 10}) {
        Row().width(8).height(8).borderRadius(4).backgroundColor(accent)
        Text('核对新版本的部署记录和设备返回路径').fontSize(16).fontColor(ink).layoutWeight(1)
          .maxLines(this.wrapTitles ? 2 : 1).textOverflow({overflow: TextOverflow.Ellipsis})
        Text(this.localized('run-status','运行中')).fontSize(12).fontColor(accent)
      }.width('100%').constraintSize({minHeight: this.rowHeight || 48})
        .padding({left:10,right:9,top:8,bottom:8}).backgroundColor(fill).borderRadius(12)
      this.option(this.localized('line-wrap','标题最多显示两行'), this.wrapTitles, () => { this.wrapTitles = !this.wrapTitles; this.save() })
      Text('最小行高').fontSize(14).fontColor(grey)
      ForEach([0, 52, 64, 76], (height: number) => {
        this.option(height ? height + ' vp' : this.localized('automatic','自动'), this.rowHeight === height, () => {
          this.rowHeight = height
          this.save()
        })
      }, (height: number) => String(height))
    } else if (this.page === 'projects') {
      this.projectList()
    } else if (this.page === 'about/storage') {
      Text('离线会话摘要 · ' + this.cacheCount + ' 条').fontSize(16).fontColor(ink)
      Text('全部环境 · ' + this.displaySize(this.cacheBytes)).fontSize(14).fontColor(grey)
      if (this.session.workspaceKey) {
        Text((this.environment?.label || '当前 Studio') + ' · ' + this.workspaceCount + ' 条 · ' + this.displaySize(this.workspaceBytes))
          .fontColor(grey).fontSize(14)
        Button('仅清除本环境的离线摘要').fontColor(ink).backgroundColor(fill)
          .enabled(!this.clearing && this.workspaceCount > 0).onClick(() => this.confirmClear(true))
      }
      if (this.cacheStatus) { Text(this.cacheStatus).fontSize(14).fontColor(grey) }
      Button('刷新').enabled(!this.clearing).onClick(() => this.inspectCache())
      Button('清除全部离线会话缓存').fontColor(ink).backgroundColor(fill)
        .enabled(!this.clearing && this.cacheCount > 0).onClick(() => this.confirmClear())
    } else if (this.page === 'about/licenses/t3') {
      Text('T3 Code · MIT').fontSize(18).fontWeight(FontWeight.Medium).fontColor(ink)
      Text(t3Notice).fontSize(14).lineHeight(21).fontColor(ink).copyOption(CopyOptions.InApp)
    } else if (this.page === 'appearance') {
      this.content('appearance')
      this.option(this.localized('rows','会话行'), false, () => { this.page = 'appearance/rows' })
    } else if (this.page && this.page !== 'about/licenses') {
      ForEach([this.page], (path: string) => {
        this.content(path.split('/').pop() || '')
      }, (path: string) => path)
    }
    this.list()
  }

  build() {
    Column() {
      Row({ space: 6 }) {
        Button('‹').width(44).height(44).fontSize(26).backgroundColor(paper).fontColor(ink)
          .accessibilityText(this.localized('back',this.page ? '返回上一级' : '返回会话')).onClick(() => this.back())
        Text(this.localized(this.page === 'appearance/rows' ? 'rows' : this.page === 'project-grouping' ? 'general' : this.page,settingsTitle(this.page))).fontSize(21).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
      }.width('100%').padding({ left: 8, right: 12, top: 6, bottom: 6 })
      Divider().color(line)
      Scroll() {
        Column({ space: 9 }) {
          this.detail()
        }.width('100%').alignItems(HorizontalAlign.Start).padding(16).constraintSize({ maxWidth: 560 })
      }.width('100%').layoutWeight(1).align(Alignment.Top).id('settings-' + this.page)
    }.width('100%').height('100%').backgroundColor(paper)
  }
}
