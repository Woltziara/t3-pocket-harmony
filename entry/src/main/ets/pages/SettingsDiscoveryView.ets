import { Session, Project } from '../Wire'
import { taskWrite, sessionPermissions, studioRead, subscribe, fetchMcp, settingsSpeechModels } from '../Studio'
import { DiscoveryItem, ImportedSessions, discoveryItems, discoveryMethod, discoveryScope,
  generatorItems, switchPayload, modelPayload, selectionPayload, settingString } from '../SettingsDiscovery'

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const fill = $r('app.color.ui_fill')
const accent = $r('app.color.ui_accent')
const amber = $r('app.color.ui_attention')

interface CatalogInput {}
interface ModelInput { id: string; refresh: boolean }
interface SessionListInput { instanceId: string; projectId: string; cursor?: string }
interface GrantFrame { type: string }

@Component
export struct SettingsDiscoveryView {
  @Prop @Watch('refresh') session: Session
  @Prop @Watch('refresh') online: boolean
  @Prop projects: Project[]
  @Prop section: string
  @State saving: boolean = false
  @State notice: string = ''
  @State rows: DiscoveryItem[] = []
  @State search: string = ''
  @State busy: boolean = false
  @State error: string = ''
  @State detail: number = -1
  @State projectId: string = ''
  @State nested: DiscoveryItem[] = []
  @State nestedBusy: boolean = false
  @State nestedError: string = ''
  @State next: string = ''
  @State filter: string = ''
  private request: number = 0
  private leaf: number = 0
  private stop?: () => void
  private grants: string[] = []

  aboutToAppear(): void { this.refresh() }

  release(): void {
    this.request++
    this.leaf++
    this.stop?.()
    this.stop = undefined
  }

  aboutToDisappear(): void { this.release() }

  failed(): void {
    this.rows = []
    this.detail = -1
    this.busy = false
    this.error = '当前 Studio 未能提供这些数据，请检查服务版本和配对权限。'
  }

  async refresh(): Promise<void> {
    this.release()
    this.notice = ''
    this.saving = false
    this.rows = []
    this.search = ''
    this.error = ''
    this.detail = -1
    this.grants = []
    this.nested = []
    this.busy = false
    if (!this.online || !this.session.environmentId) { this.error = 'Studio 未连接'; return }
    this.busy = true
    const version = this.request
    const target = this.session
    const section = this.section
    try {
      const grants = await sessionPermissions(target)
      if (version !== this.request) return
      this.grants = grants
      const scope = discoveryScope(section)
      if (!grants.includes(scope)) {
        this.error = '当前配对没有 ' + scope + ' 权限'
        this.busy = false
        return
      }
      const method = discoveryMethod(section)
      const payload: CatalogInput = {}
      if (section === 'access/clients') {
        this.stop = subscribe(target,method,payload,(data: Object) => {
          if (version !== this.request) return
          if ((data as GrantFrame).type !== 'snapshot') {
            this.release()
            this.failed()
            this.error = '授权列表发生变化，请刷新'
            return
          }
          try {
            this.rows = discoveryItems(data,section,target.environmentId || '')
            this.busy = false
          } catch (e) { this.failed() }
        }, () => {
          if (version === this.request) this.failed()
        })
        return
      }
      let source: Object
      if (section === 'tools/servers') source = await fetchMcp(target)
      else if (section === 'voice/advanced/models') source = await settingsSpeechModels(target)
      else source = await studioRead(target, method, payload)
      if (version !== this.request) return
      this.rows = discoveryItems(source,section,target.environmentId || '')
      this.busy = false
    } catch (e) {
      if (version === this.request) this.failed()
    }
  }

  confirmSelection(row: DiscoveryItem, choice: DiscoveryItem): void {
    if (this.busy || this.saving || !this.online || !this.grants.includes('settings:write')) return
    const version = this.request
    this.getUIContext().showAlertDialog({
      title:'更改「' + row.title + '」？',
      message:'当前 Studio 的所有项目将使用 ' + choice.note + '。已有会话保留原模型。',
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:'保存',action:() => {
        if (version === this.request) this.saveSwitch(row,false,false,choice)
      }}
    })
  }

  confirmSwitch(row: DiscoveryItem, favorite: boolean = false): void {
    if (this.busy || this.saving || !this.online || !this.grants.includes('settings:write')) return
    const version = this.request
    const current = row.action === 'model' ? (favorite ? row.favorite === true : row.hidden === true) :
      row.note === settingString(true)
    let next = current ? '关闭' : '开启'
    if (row.action === 'model') next = favorite ? (current ? '取消收藏' : '收藏') : (current ? '显示' : '隐藏')
    this.getUIContext().showAlertDialog({
      title:next + '「' + row.title + '」？',
      message:'将修改当前 Studio 的环境设置，影响使用这个环境的其他设备。',
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:next,action:() => { if (version === this.request) this.saveSwitch(row,current,favorite) }}
    })
  }

  async saveSwitch(row: DiscoveryItem, current: boolean, favorite: boolean, choice?: DiscoveryItem): Promise<void> {
    if (!this.online || this.busy || this.saving) return
    const target = this.session
    const environmentId = target.environmentId || ''
    const version = this.request
    const page = this.section
    const field = row.identifier
    const input: CatalogInput = {}
    this.saving = true
    this.notice = '正在核对环境和权限…'
    let sent = false
    try {
      const scopes = await sessionPermissions(target)
      if (version !== this.request) return
      if (!scopes.includes('orchestration:read') || !scopes.includes('settings:write')) throw new Error('scope')
      const latest = await studioRead(target,'server.getConfig',input)
      if (version !== this.request || !this.online || this.session.environmentId !== environmentId) return
      const payload: Object = choice ? selectionPayload(latest,page,environmentId,scopes,row,choice) :
        row.action === 'model' ? modelPayload(latest,page,environmentId,scopes,row,favorite) :
        switchPayload(latest,page,environmentId,scopes,field,current)
      this.notice = '正在保存到 Studio…'
      sent = true
      await taskWrite(target,'server.updateSettings',payload)
      if (version !== this.request) return
      const after = await studioRead(target,'server.getConfig',input)
      if (version !== this.request) return
      this.rows = discoveryItems(after,page,environmentId)
      this.detail = -1
      const updated = this.rows.find((item: DiscoveryItem) => item.identifier === field && item.providerCode === row.providerCode)
      const matches = choice ? updated?.note === choice.note : row.action === 'model' ? (favorite ? updated?.favorite : updated?.hidden) === !current :
        updated?.note === settingString(!current)
      this.notice = matches ?
        '已保存到当前 Studio' : '当前值与预期不同，请刷新核对'
    } catch (e) {
      if (version === this.request) {
        this.notice = sent ? '无法确认是否已保存，请刷新核对' : '当前值、权限或连接可能已变化，请刷新后重试'
        this.grants = []
      }
    } finally {
      if (version === this.request) this.saving = false
    }
  }

  expand(index: number): void {
    this.leaf++
    this.detail = this.detail === index ? -1 : index
    this.nested = []
    this.next = ''
    this.filter = ''
    this.projectId = ''
    this.nestedBusy = false
    this.nestedError = ''
  }

  async readModels(id: string): Promise<void> {
    if (this.nestedBusy || !this.online || !this.grants.includes('orchestration:read')) return
    const version = ++this.leaf
    this.nestedBusy = true
    this.nestedError = ''
    this.nested = []
    try {
      const input: ModelInput = {id:id, refresh:false}
      const reply = await studioRead(this.session,'server.listTextGeneratorModels',input)
      if (version !== this.leaf) return
      this.nested = generatorItems(reply)
      if (!this.nested.length) this.nestedError = '服务未列出模型'
    } catch (e) {
      if (version === this.leaf) this.nestedError = '无法获取模型，请检查服务状态和权限'
    } finally {
      if (version === this.leaf) this.nestedBusy = false
    }
  }

  async readSessions(id: string, projectId: string, more: boolean): Promise<void> {
    if (this.nestedBusy || !this.online || !this.grants.includes('orchestration:read')) return
    const version = ++this.leaf
    const input: SessionListInput = {instanceId:id,projectId:projectId}
    if (more && this.next) input.cursor = this.next
    if (!more) { this.nested = []; this.next = '' }
    this.projectId = projectId
    this.nestedBusy = true
    this.nestedError = ''
    try {
      const reply = await studioRead(this.session,'server.listAcpRegistrySessions',input) as ImportedSessions
      if (version !== this.leaf) return
      if (!this.projects.some((p: Project) => p.id === projectId && !p.archivedAt) || !Array.isArray(reply.sessions)) {
        this.nestedError = '项目或原生会话目录不可用'
        return
      }
      const items = this.nested.slice()
      for (const row of reply.sessions) {
        const caption = row.nativeHistoryPending ? '待同步' : row.importedThreadId ? '已导入' : '未导入'
        items.push(new DiscoveryItem(row.title || '未命名会话',caption + ' · ' + (row.updatedAt || '时间未知')))
      }
      this.nested = items
      this.next = reply.longNextCursor || reply.nextCursor || ''
      if (!items.length && !this.next) this.nestedError = '所选项目没有原生会话'
    } catch (e) {
      if (version === this.leaf) this.nestedError = '读取原生会话失败，请重试'
    } finally {
      if (version === this.leaf) this.nestedBusy = false
    }
  }

  @Builder
  subrows(row: DiscoveryItem) {
    if (row.action === 'selection') {
      if (this.grants.includes('settings:write')) {
        TextInput({text:this.filter,placeholder:'搜索模型名称、实例或 ID'}).fontColor(ink).height(42)
          .onChange((value: string) => { this.filter = value })
        ForEach(row.choices.filter((item: DiscoveryItem) => this.matches(item,this.filter)),
          (item: DiscoveryItem) => {
            Button(item.title + ' · ' + item.note).fontColor(item.note === row.note ? accent : ink)
              .backgroundColor($r('app.color.ui_canvas')).fontSize(14).enabled(!this.saving && this.online && item.note !== row.note)
              .onClick(() => this.confirmSelection(row,item))
          }, (item: DiscoveryItem) => item.note)
        if (!row.choices.some((item: DiscoveryItem) => this.matches(item,this.filter))) {
          Text('没有匹配的可用模型').fontColor(grey).fontSize(13)
        }
      } else {
        Text('当前连接无设置写入权限').fontColor(grey).fontSize(13)
      }
    } else if (row.action === 'toggle') {
      if (this.grants.includes('settings:write')) {
        Button(row.note === settingString(true) ? '关闭' : '开启')
          .enabled(!this.saving && this.online).onClick(() => this.confirmSwitch(row))
      } else {
        Text('刷新并确认当前配对有设置写入权限后可修改').fontColor(grey).fontSize(13)
      }
    } else if (row.action === 'model') {
      if (this.grants.includes('settings:write')) {
        Row({space:8}) {
          if (row.favorite !== undefined) {
            Button(row.favorite ? '取消收藏' : '收藏').enabled(!this.saving && this.online)
              .onClick(() => this.confirmSwitch(row,true))
          }
          if (row.hidden !== undefined) {
            Button(row.hidden ? '重新显示' : '从选择器隐藏').enabled(!this.saving && this.online)
              .onClick(() => this.confirmSwitch(row,false))
          }
        }
      } else {
        Text('当前连接没有模型偏好写入权限').fontColor(grey).fontSize(13)
      }
    } else if (row.action === 'generatorModels') {
      if (this.grants.includes('orchestration:read')) {
        Button('查看模型').enabled(!this.nestedBusy).onClick(() => this.readModels(row.identifier))
      } else {
        Text('当前配对没有读取此服务模型的设置权限').fontColor(grey).fontSize(13)
      }
    } else if (row.action === 'sessions') {
      Text('原生会话 · 选择项目').fontColor(ink).fontSize(15)
      if (!this.projects.some((p: Project) => !p.archivedAt)) {
        Text('当前环境没有可用项目').fontColor(grey).fontSize(13)
      }
      ForEach(this.projects.filter((p: Project) => !p.archivedAt),(project: Project) => {
        Button(project.title).fontColor(this.projectId === project.id ? accent : ink)
          .backgroundColor($r('app.color.ui_canvas')).enabled(!this.nestedBusy)
          .onClick(() => this.readSessions(row.identifier, project.id,false))
      },(project: Project) => project.id)
    }
    if (this.nestedBusy) { Text('正在读取…').fontColor(grey).fontSize(13) }
    if (this.nestedError) { Text(this.nestedError).fontColor(amber).fontSize(13) }
    if (this.nested.length) {
      TextInput({text:this.filter,placeholder:'筛选列表'}).fontColor(ink).height(42)
        .onChange((value: string) => { this.filter = value })
      ForEach(this.nested.filter((item: DiscoveryItem) => this.matches(item,this.filter)),
        (item: DiscoveryItem) => {
          Text(item.title).fontColor(ink).fontSize(14)
          Text(item.note).fontColor(grey).fontSize(13).copyOption(CopyOptions.InApp)
        }, (item: DiscoveryItem, i: number) => item.title + item.note + i)
    }
    if (row.action === 'sessions' && this.next) {
      Button('加载更多会话').enabled(!this.nestedBusy)
        .onClick(() => this.readSessions(row.identifier,this.projectId,true))
    }
  }

  matches(row: DiscoveryItem, query: string): boolean {
    return (row.title + ' ' + row.note + ' ' + row.details.join(' ')).toLowerCase().includes(query.trim().toLowerCase())
  }

  @Builder
  item(row: DiscoveryItem, index: number) {
    Column({space:7}) {
      Row({space:8}) {
        Column({space:4}) {
          Text(row.title).fontColor(ink).fontSize(16).copyOption(CopyOptions.InApp)
          if (row.note) { Text(row.note).fontColor(grey).fontSize(14).copyOption(CopyOptions.InApp) }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (row.details.length || row.action) {
          Button(this.detail === index ? '收起' : '详情').fontSize(14)
            .fontColor(accent).backgroundColor($r('app.color.ui_canvas'))
            .accessibilityText(row.title + (this.detail === index ? '，收起' : '，详情'))
            .onClick(() => this.expand(index))
        }
      }.width('100%')
      if (this.detail === index) {
        ForEach(row.details,(text: string) => {
          Text(text).fontColor(ink).fontSize(14).copyOption(CopyOptions.InApp)
        }, (text: string, i: number) => i + ':' + text)
        this.subrows(row)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(fill).padding(12).borderRadius(12)
  }

  build() {
    Column({space:10}) {
      Row({space:10}) {
        Text(this.busy ? '正在读取 Studio…' : '当前环境 · ' + (this.error ? '不可用' : this.rows.length + ' 项'))
          .fontSize(13).fontColor(grey).layoutWeight(1)
        Button('刷新').fontSize(14).enabled(this.online && !this.saving).onClick(() => this.refresh())
      }.width('100%')
      if (this.notice) { Text(this.notice).fontSize(14).fontColor(ink) }
      if (this.error) { Text(this.error).fontSize(14).fontColor(amber) }
      else if (!this.busy && !this.rows.length) { Text('未发现可显示的条目').fontSize(15).fontColor(grey) }
      if (this.rows.length > 3 || this.section === 'voice/advanced/models' || this.section === 'providers/models') {
        TextInput({text:this.search,placeholder:'搜索名称、标识或状态'}).fontColor(ink)
          .onChange((text: string) => { this.search = text; this.expand(-1) })
      }
      ForEach(this.rows.filter((item: DiscoveryItem) => this.matches(item,this.search)),
        (item: DiscoveryItem,index: number) => {
          this.item(item,index)
        }, (item: DiscoveryItem, index: number) => item.title + ':' + index + ':' + item.note)
      if (this.rows.length && !this.rows.some((item: DiscoveryItem) => this.matches(item,this.search))) {
        Text('没有匹配的条目').fontColor(grey).fontSize(14)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
