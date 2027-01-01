import { preferences } from '@kit.ArkData'
import { Session, Environment } from '../Wire'
import { describe, restore, sessionPermissions, studioRead, taskWrite, removeIdleStudio } from '../Studio'
import { endpointOrigin } from '../SettingsAccess'
import { StudioRecord, StudioAccess, studioIcons, studioIconNames, studioKeys, studioGroups,
  studioGroup, studioAccess, studioUpdate, orderedStudios, localStudioChange, routeAvailable } from '../SettingsStudios'

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const accent = $r('app.color.ui_accent')
const fill = $r('app.color.ui_fill')
interface IdentityInput {}

@Component
export struct SettingsStudioPage {
  @Prop session: Session
  @Prop @Watch('load') section: string
  @Link selectedKey: string
  prefs?: preferences.Preferences
  changed: () => void = () => {}
  choose: (key: string) => void = () => {}
  pair: (url: string,expectedId: string) => void = () => {}
  reconnect: () => void = () => {}
  open: (key: string,page: string) => void = () => {}
  @State entries: StudioRecord[] = []
  @State message: string = ''
  @State pending: boolean = false
  @State checking: boolean = false
  @State draft: string = ''
  @State checkedUrl: string = ''
  @State profile?: StudioAccess = undefined
  @State displayName: string = ''
  @State icon: string = ''
  @State machineName: string = ''
  private revision: number = 0

  aboutToAppear(): void { this.load() }
  aboutToDisappear(): void { this.revision++ }

  readKeys(field: string): string[] {
    return studioKeys(String(this.prefs?.getSync(field,'[]') ?? '[]'))
  }

  async load(): Promise<void> {
    const version = ++this.revision
    this.pending = true
    this.message = ''
    this.profile = undefined
    this.checkedUrl = ''
    this.machineName = ''
    const active = this.session.workspaceKey || ''
    try {
      const ids = this.readKeys('studioKeys')
      if (active && !ids.includes(active)) ids.unshift(active)
      const pinned = this.readKeys('pinnedStudios')
      const disabled = this.readKeys('disabledStudios')
      const rows: StudioRecord[] = []
      for (const key of ids) {
        try {
          const source = key === active ? this.session : await restore(key)
          if (version !== this.revision) return
          if (!source || source.workspaceKey !== key || !endpointOrigin(source.origin)) continue
          rows.push({key:key,origin:source.origin,environmentId:source.environmentId || '',
            enabled:key === active || !disabled.includes(key),pinned:pinned.includes(key)})
        } catch (e) {}
      }
      if (version !== this.revision) return
      this.entries = rows
      if (!rows.some((p: StudioRecord) => p.key === this.selectedKey)) this.selectedKey = active
      this.draft = this.current()?.origin || ''
      if (!this.current()) this.message = '当前设备尚无可用连接'
    } catch (e) {
      if (version === this.revision) this.message = '读取已存连接失败，请解锁后重试'
    } finally {
      if (version === this.revision) this.pending = false
    }
  }

  current(): StudioRecord | undefined {
    return this.entries.find((row: StudioRecord) => row.key === this.selectedKey)
  }

  routes(): StudioRecord[] {
    const target = this.current()
    if (!target) return []
    return this.entries.filter((row: StudioRecord) => studioGroup(row) === studioGroup(target))
  }

  async saveLocal(field: string, next: string[]): Promise<boolean> {
    if (!this.prefs || this.pending || this.checking) return false
    const prefs = this.prefs
    const saved = this.readKeys(field)
    const version = this.revision
    this.pending = true
    try {
      prefs.putSync(field,JSON.stringify(next))
      await prefs.flush()
    } catch (e) {
      try { prefs.putSync(field,JSON.stringify(saved)); await prefs.flush() } catch (ignored) {}
      if (version === this.revision) { this.message = '偏好未能保存，请重试'; this.pending = false }
      return false
    }
    this.changed()
    if (version === this.revision) await this.load()
    return true
  }

  adjust(field: string,include: boolean): void {
    const active = this.session.workspaceKey || ''
    if (field === 'disabledStudios' && include && this.routes().some((p: StudioRecord) => p.key === active)) {
      this.message = '请先切换到另一台 Studio，再停用此环境'
      return
    }
    const ids = this.readKeys('studioKeys')
    const rows = this.entries.filter((p: StudioRecord) => ids.includes(p.key))
    if (!rows.some((p: StudioRecord) => p.key === this.selectedKey)) {
      this.message = '请先保存当前连接'
      return
    }
    this.saveLocal(field,localStudioChange(this.readKeys(field),rows,this.selectedKey,include))
  }

  reorder(row: StudioRecord,delta: number): void {
    const keys = this.readKeys('studioKeys')
    if (keys.join(',') !== this.entries.map((p: StudioRecord) => p.key).join(',')) {
      this.message = '连接列表已变化，请刷新后再调整'
      return
    }
    this.saveLocal('studioKeys',orderedStudios(this.entries,row.key,delta))
  }

  async probe(row: StudioRecord,address: string): Promise<Environment> {
    const endpoint = endpointOrigin(address)
    if (!endpoint || !row.environmentId) throw new Error('address')
    const target: Session = {origin:endpoint,token:'',environmentId:row.environmentId}
    const env = await describe(target)
    if (env.environmentId !== row.environmentId) throw new Error('invalid-target')
    return env
  }

  async verifyAddress(row: StudioRecord): Promise<void> {
    if (this.checking || this.pending) return
    const version = this.revision
    const url = endpointOrigin(this.draft)
    this.checkedUrl = ''
    if (!url || url === endpointOrigin(row.origin)) { this.message = '请输入新的 HTTPS 根地址'; return }
    if (this.entries.some((item: StudioRecord) => endpointOrigin(item.origin) === url)) {
      this.message = '已保存此地址，请在连接列表切换或重新配对'
      return
    }
    this.checking = true
    this.message = '正在核对环境标识和协议…'
    try {
      const env = await this.probe(row,url)
      if (version !== this.revision || endpointOrigin(this.draft) !== url || this.selectedKey !== row.key) return
      this.checkedUrl = url
      this.message = '环境已核对 · ' + (env.label || 'Studio') + ' · 协议 ' + env.orchestrationProtocolVersion
    } catch (e) {
      if (version === this.revision) this.message = '地址未通过核对，请检查 Studio 版本、环境标识和 cpolar 转发。'
    } finally {
      if (version === this.revision) this.checking = false
    }
  }

  async readIdentity(row: StudioRecord, target: Session): Promise<StudioAccess> {
    if (!routeAvailable(row,target,row.environmentId) || !row.enabled) throw new Error('route')
    const grants = await sessionPermissions(target)
    if (!grants.includes('orchestration:read')) throw new Error('scope')
    const input: IdentityInput = {}
    const config = await studioRead(target,'server.getConfig',input)
    return studioAccess(config,row.environmentId,grants)
  }

  async inspect(row: StudioRecord): Promise<void> {
    if (this.pending || this.checking || !row.enabled) return
    const version = this.revision
    this.checking = true
    this.profile = undefined
    this.message = '正在读取 Studio 元数据…'
    try {
      const studio = await restore(row.key)
      if (!studio || version !== this.revision) throw new Error('missing')
      const env = await this.probe(row,row.origin)
      const profile = await this.readIdentity(row,studio)
      if (version !== this.revision || row.key !== this.selectedKey) return
      this.machineName = env.label || 'Studio'
      this.profile = profile
      this.displayName = profile.name
      this.icon = profile.icon
      this.message = '已连接 · Studio ' + env.serverVersion + ' · 协议 ' + env.orchestrationProtocolVersion
    } catch (e) {
      if (version === this.revision) this.message = '读取环境失败，请检查连接和权限后重试'
    } finally {
      if (version === this.revision) this.checking = false
    }
  }

  confirmIdentity(row: StudioRecord): void {
    if (this.checking || this.pending || !this.profile) return
    const version = this.revision
    this.getUIContext().showAlertDialog({
      title:'修改 Studio 名称或图标？',
      message:row.origin + ' 的其他设备也会看到该修改。名称留空会恢复机器默认名。',
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:'保存',action:() => { if (version === this.revision) this.saveIdentity(row) }}
    })
  }

  async saveIdentity(row: StudioRecord): Promise<void> {
    if (this.pending || this.checking || !this.profile) return
    const previous = this.profile
    const version = this.revision
    const name = this.displayName.trim()
    const icon = this.icon
    this.checking = true
    let sent = false
    try {
      const target = await restore(row.key)
      if (!target || version !== this.revision || !this.readKeys('studioKeys').includes(row.key)) throw new Error('missing')
      const current = await this.readIdentity(row,target)
      if (version !== this.revision || this.selectedKey !== row.key || this.displayName.trim() !== name ||
        this.icon !== icon || this.readKeys('disabledStudios').includes(row.key)) throw new Error('stale')
      const input = studioUpdate(current,previous,name,icon)
      sent = true
      await taskWrite(target,'server.updateSettings',input)
      if (version !== this.revision) return
      const after = await this.readIdentity(row,target)
      if (version !== this.revision) return
      this.profile = after
      this.displayName = after.name
      this.icon = after.icon
      this.message = after.name === name && after.icon === icon ? '已保存到 Studio' : '服务端状态有变化，请复核'
      if (row.key === this.session.workspaceKey) this.reconnect()
    } catch (e) {
      if (version === this.revision) this.message = sent ? '无法确认保存结果，请重新读取' : '环境、授权或已有设置已变化，请重新读取'
    } finally {
      if (version === this.revision) this.checking = false
    }
  }


  confirmRemoval(row: StudioRecord): void {
    if (this.pending || this.checking || row.key === this.session.workspaceKey) return
    const version = this.revision
    this.getUIContext().showAlertDialog({
      title:'从本机移除此连接？',
      message:row.origin + ' 的配对信息会从此设备删除。会话、其他地址和未发送草稿都保留。再次连接需要重新配对。',
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:'移除地址',action:() => { if (version === this.revision) this.removeRoute(row) }}
    })
  }

  async removeRoute(row: StudioRecord): Promise<void> {
    if (this.pending || this.checking || !this.prefs || row.key === this.session.workspaceKey) return
    const active = this.session.workspaceKey || ''
    const version = this.revision
    this.pending = true
    let erased = false
    try {
      const saved = this.readKeys('studioKeys')
      if (!active || !saved.includes(row.key) || row.key === active) throw new Error('active')
      await removeIdleStudio(row.key,active)
      erased = true
      for (const name of ['studioKeys','pinnedStudios','disabledStudios']) {
        const value = this.readKeys(name).filter((key: string) => key !== row.key)
        this.prefs.putSync(name,JSON.stringify(value))
      }
      await this.prefs.flush()
    } catch (e) {
      if (version === this.revision) this.message = erased ? '地址已解除，索引清理待刷新' : '地址未移除，请确认当前工作区并重试'
    } finally {
      if (version === this.revision) this.pending = false
    }
    if (erased) {
      this.changed()
      if (version === this.revision) this.open(active,'environments/detail')
    }
  }

  @Builder
  identityEditor(row: StudioRecord) {
    if (this.profile) {
      Text(this.machineName).fontSize(18).fontColor(ink)
      if (this.profile.canRename) {
        TextInput({text:this.displayName,placeholder:'使用机器默认名称'}).maxLength(64)
          .fontColor(ink).onChange((name: string) => { this.displayName = name })
      } else {
        Text('名称由当前服务版本、配对权限或组织策略控制。').fontSize(13).fontColor(grey)
      }
      if (this.profile.canChangeIcon) {
        Text('环境图标').fontSize(14).fontColor(grey)
        Flex({wrap:FlexWrap.Wrap}) {
          ForEach(studioIcons,(value: string,i: number) => {
            Button(studioIconNames[i] + (this.icon === value ? ' ✓' : '')).height(42).margin(3)
              .backgroundColor(fill).fontColor(this.icon === value ? accent : ink)
              .onClick(() => { this.icon = value })
          },(value: string) => value)
        }.width('100%')
      }
      if (this.profile.canRename || this.profile.canChangeIcon) {
        Button('保存到 Studio').enabled(!this.checking && (this.icon !== this.profile.icon ||
          this.displayName.trim() !== this.profile.name)).onClick(() => this.confirmIdentity(row))
      }
    }
  }

  @Builder
  studioDetails(row: StudioRecord) {
    Text(row.key === this.session.workspaceKey ? '当前连接' : row.enabled ? '已保存' : '已停用')
      .fontColor(grey).fontSize(14)
    Text(row.origin).fontColor(ink).fontSize(16).copyOption(CopyOptions.InApp)
    Row({space:8}) {
      Button(row.pinned ? '取消置顶' : '置顶环境').layoutWeight(1).fontColor(accent).backgroundColor(fill)
        .onClick(() => this.adjust('pinnedStudios',!row.pinned))
      if (!this.routes().some((p: StudioRecord) => p.key === this.session.workspaceKey)) {
        Button(row.enabled ? '停用环境' : '启用环境').layoutWeight(1).fontColor(accent).backgroundColor(fill)
          .onClick(() => this.adjust('disabledStudios',row.enabled))
      }
    }.width('100%')
    if (row.enabled) {
      if (row.key !== this.session.workspaceKey) {
        Button('切换到此 Studio').width('100%').onClick(() => this.choose(row.key))
      } else {
        Button('重新连接当前环境').width('100%').onClick(() => this.reconnect())
      }
      Button('读取名称、图标与版本').width('100%').onClick(() => this.inspect(row))
      this.identityEditor(row)
    }
    Text('连接地址').fontColor(grey).fontSize(14)
    ForEach(this.routes(),(route: StudioRecord,index: number) => {
      Button(String(index+1) + ' · ' + route.origin + (route.key === this.session.workspaceKey ? ' · 当前' : ''))
        .width('100%').fontColor(ink).backgroundColor(fill)
        .onClick(() => this.open(route.key,'environments/detail/route'))
    },(route: StudioRecord,index: number) => route.key + ':' + index)
  }

  @Builder
  routeEditor(row: StudioRecord) {
    Text(row.origin).fontSize(16).fontColor(ink).copyOption(CopyOptions.InApp)
    Text('手动 HTTPS · 顺序决定本机显示的首选连接。当前连接不会自动切换。').fontSize(14).fontColor(grey)
    if (this.routes().length > 1) {
      Row({space:8}) {
        Button('上移地址').enabled(this.routes()[0]?.key !== row.key).onClick(() => this.reorder(row,-1))
        Button('下移地址').enabled(this.routes()[this.routes().length-1]?.key !== row.key).onClick(() => this.reorder(row,1))
      }.width('100%')
    }
    if (row.enabled && row.key !== this.session.workspaceKey) {
      Button('使用此连接').onClick(() => this.choose(row.key))
    }
    if (row.enabled && row.environmentId) {
      Button('重新配对此地址').fontColor(accent).backgroundColor(fill)
        .onClick(() => this.pair(endpointOrigin(row.origin),row.environmentId))
      Text('添加或更换地址').fontSize(16).fontColor(ink)
      Text('仅支持 HTTPS 根地址。先匿名核对环境，再用新地址的 cpolar 配对链接确认。原配对会保留为备用。')
        .fontSize(14).lineHeight(21).fontColor(grey)
      TextInput({text:this.draft,placeholder:'https://studio.example'}).maxLength(260).fontColor(ink)
        .onChange((value: string) => { this.draft = value; this.checkedUrl = ''; this.message = '' })
      Button('核对地址').enabled(!!endpointOrigin(this.draft) && endpointOrigin(this.draft) !== endpointOrigin(row.origin))
        .onClick(() => this.verifyAddress(row))
      if (this.checkedUrl && this.checkedUrl === endpointOrigin(this.draft)) {
        Text(this.checkedUrl).fontColor(ink).fontSize(15)
        Button('使用新地址配对').onClick(() => this.pair(this.checkedUrl,row.environmentId))
      }
    }
    if (row.key !== this.session.workspaceKey) {
      Button('移除此地址').fontColor(ink).backgroundColor(fill).onClick(() => this.confirmRemoval(row))
    } else {
      Text('当前地址受保护。如需删除，请先切换到其他连接，或在环境页解除配对。').fontColor(grey).fontSize(13)
    }
  }

  build() {
    Column({space:10}) {
      if (this.message) { Text(this.message).fontColor(grey).fontSize(14).lineHeight(21) }
      if (this.pending) { Text('正在读取设备连接…').fontColor(grey).fontSize(14) }
      if (this.section === 'environments/detail') {
        ForEach(studioGroups(this.entries,this.session.workspaceKey || ''),(studio: StudioRecord) => {
          Button((studio.pinned ? '已置顶 · ' : '') + studio.origin + (studio.enabled ? '' : ' · 已停用'))
            .width('100%').backgroundColor(fill).fontColor(studioGroup(studio) === studioGroup(this.current() || studio) ? accent : ink)
            .onClick(() => { this.selectedKey = studio.key; this.load() })
        }, (studio:StudioRecord) => studio.key + ':' + String(studio.pinned) + ':' + String(studio.enabled))
      }
      ForEach(this.entries.filter((p: StudioRecord) => p.key === this.selectedKey),(row: StudioRecord) => {
        if (this.section === 'environments/detail/route') { this.routeEditor(row) }
        else { this.studioDetails(row) }
      },(row: StudioRecord) => row.key + ':' + row.origin + ':' + this.section + ':' + String(row.pinned) + ':' + String(row.enabled))
      if (this.checking) { Text('正在核对…').fontColor(grey).fontSize(14) }
      Button('刷新环境列表').onClick(() => this.load())
    }.width('100%').alignItems(HorizontalAlign.Start).enabled(!this.pending && !this.checking)
  }
}
