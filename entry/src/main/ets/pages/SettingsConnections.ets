import { common } from '@kit.AbilityKit'
import { markdownLink } from '../Markdown'
import { ReviewPanel } from './ReviewPanel'
import { studioKeys } from '../SettingsStudios'
import { preferences } from '@kit.ArkData'
import { Session, Project } from '../Wire'
import { issuePeerApproval, restore, issueDevicePairing, revokeDevicePairing, sessionPermissions, studioRead, taskWrite } from '../Studio'
import { SavedPeer, selectPeer, pairingChoices, scopeLabels, readPairScopes, validateDelegation, connectionScopeError, endpointOrigin,
  peerDraft, peerLabels, peerLevels, routingModes, routingTitles, routingEndpointKey, effectiveRouting,
  parsePullLink, routedPreview, RoutingAccount, RoutingMatch, LookupIdentity, PullPreview } from '../SettingsAccess'

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const accent = $r('app.color.ui_accent')
const fill = $r('app.color.ui_fill')
interface ConfigQuery {}
interface PeerResult { environmentId: string; label: string; access: string }

@Component
export struct SettingsConnections {
  @Prop @Watch('refresh') session: Session
  @Prop @Watch('refresh') online: boolean
  @Prop section: string
  @Prop projects: Project[] = []
  prefs?: preferences.Preferences
  onLinked: () => void = () => {}
  @State choices: string[] = []
  @State selected: string[] = []
  @State pending: boolean = false
  @State allowed: boolean = false
  @State message: string = ''
  @State label: string = ''
  @State expiry: string = ''
  @State grantId: string = ''
  @State reveal: boolean = false
  @State link: string = ''
  @State peers: SavedPeer[] = []
  @State selectedPeer: string = ''
  @State host: string = ''
  @State code: string = ''
  @State level: number = 0
  @State mode: string = 'off'
  @State canAct: boolean = false
  @State projectId: string = ''
  @State address: string = ''
  @State preview: string = ''
  @State verifiedRef: string = ''
  @State reviewing: boolean = false
  private generation: number = 0
  private timer: number = -1

  aboutToAppear(): void { this.refresh() }
  aboutToDisappear(): void { this.clearTemporary() }

  clearTemporary(): void {
    this.generation++
    this.clearLink()
    this.code = ''
    this.host = ''
    this.peers = []
    this.selectedPeer = ''
    this.clearPreview()
    this.address = ''
    this.selected = []
    this.choices = []
    this.projectId = ''
    this.canAct = false
    this.level = 0
    this.allowed = false
  }

  clearLink(): void {
    this.link = ''
    this.grantId = ''
    this.expiry = ''
    this.reveal = false
    if (this.timer >= 0) clearInterval(this.timer)
    this.timer = -1
  }

  routingPreferenceKey(): string {
    return 'settings.routing.' + encodeURIComponent(this.session.environmentId || '')
  }

  trust(): string {
    const connection = routingEndpointKey(this.session.environmentId || '',this.session.origin)
    if (!this.prefs || !connection) return 'off'
    try {
      return effectiveRouting(connection,String(this.prefs.getSync(this.routingPreferenceKey(),'')))
    } catch (e) {
      return 'off'
    }
  }

  async check(target: Session, peer: boolean): Promise<string[]> {
    const scopes = await sessionPermissions(target)
    if (!scopes.includes('access:write')) throw new Error('scope')
    const empty: ConfigQuery = {}
    const config = await studioRead(target,'server.getConfig',empty)
    const reason = connectionScopeError(config,target.environmentId || '',scopes,peer)
    if (reason) throw new Error('policy')
    return scopes
  }

  async savedPeers(current: Session, version: number): Promise<SavedPeer[]> {
    const peers: SavedPeer[] = []
    try {
      const keys = studioKeys(String(this.prefs?.getSync('studioKeys','[]') ?? '[]'))
      const disabled = studioKeys(String(this.prefs?.getSync('disabledStudios','[]') ?? '[]'))
      for (const key of keys) {
        if (version !== this.generation) return []
        if (disabled.includes(key) || key === current.workspaceKey) continue
        const session = await restore(key)
        if (!session || session.workspaceKey !== key) continue
        const input: SavedPeer = {key:key,origin:session.origin,environmentId:session.environmentId || ''}
        const peer = selectPeer(input,current.environmentId || '',current.origin)
        if (peer && !peers.some((p: SavedPeer) => p.origin === peer.origin)) peers.push(peer)
      }
    } catch (e) {
      return peers
    }
    return peers
  }

  pickSaved(machine?: SavedPeer): void {
    if (this.pending) return
    this.selectedPeer = machine?.key || ''
    this.host = machine?.origin || ''
    this.code = ''
    this.level = 0
    this.message = ''
  }

  async refresh(): Promise<void> {
    this.clearTemporary()
    this.pending = false
    this.mode = 'off'
    this.message = ''
    if (!this.online || !this.session.environmentId || !endpointOrigin(this.session.origin)) {
      this.message = '请先连接已配对的 HTTPS 环境'
      return
    }
    const captured = this.generation
    const target = this.session
    this.pending = true
    try {
      if (this.section === 'environments/routing') {
        if (!this.prefs) { this.message = '本机偏好暂不可用'; return }
        this.mode = this.trust()
        const scopes = await sessionPermissions(target)
        if (captured !== this.generation) return
        this.canAct = scopes.includes('source-control:write')
        this.allowed = scopes.includes('orchestration:read')
        this.projectId = this.projects.find((p: Project) => !p.archivedAt)?.id || ''
        if (!this.allowed) this.message = '当前配对未授予读取权限'
        return
      }
      const peer = this.section === 'environments/linked/add'
      const granted = await this.check(target,peer)
      if (captured !== this.generation) return
      if (peer) {
        const peers = await this.savedPeers(target,captured)
        if (captured !== this.generation) return
        this.peers = peers
      }
      this.choices = pairingChoices(granted)
      this.selected = readPairScopes.filter((scope: string) => this.choices.includes(scope))
      this.allowed = peer || this.choices.length > 0
      if (!this.allowed) this.message = '没有可以委派的权限'
    } catch (e) {
      if (captured === this.generation) this.message = this.section === 'environments/routing' ?
        '无法确认连接或本机偏好，请重试' : '需要修改授权权限，且组织策略须允许此操作。请检查当前配对和 Studio 版本。'
    } finally {
      if (captured === this.generation) this.pending = false
    }
  }

  confirmAction(): void {
    if (!this.online || this.pending || !this.allowed) return
    const captured = this.generation
    const peer = this.section === 'environments/linked/add'
    if (peer) {
      try { peerDraft(this.session.origin,this.host,this.selectedPeer ? 'pending' : this.code,peerLevels[this.level]) }
      catch (e) { this.message = '请输入其他环境的 HTTPS 根地址和有效配对码'; return }
    }
    const detail = peer ?
      (this.selectedPeer ? '将由目标 Studio 签发一次性互联码。' : '') + '当前 Studio 将连接 ' + endpointOrigin(this.host) + '。新权限为「' + peerLabels[this.level] + '」，再次关联会替换原有授权。' :
      '新设备使用此链接就能获得这些权限：' + this.selected.map((item: string) => scopeLabels[item]).join('、')
    this.getUIContext().showAlertDialog({
      title:peer ? '确认关联环境？' : '创建一次性配对链接？',
      message:detail,
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:peer ? '确认关联' : '创建链接',action:() => {
        if (captured === this.generation) this.submit(peer)
      }}
    })
  }

  async submit(peer: boolean): Promise<void> {
    if (!this.allowed || this.pending || !this.online || this.grantId) return
    const target = this.session
    const captured = this.generation
    const selected = this.selected.slice()
    const label = this.label.trim()
    const host = this.host
    const code = this.code
    const destination = this.selectedPeer
    const access = peerLevels[this.level]
    this.pending = true
    this.message = '正在重新确认环境和权限…'
    let sent = false
    let issuer: Session | undefined = undefined
    let temporaryId = ''
    let completed = false
    try {
      const scopes = await this.check(target,peer)
      if (captured !== this.generation || !this.online) return
      if (peer) {
        if (this.host !== host || this.code !== code || access !== peerLevels[this.level]) throw new Error('changed')
        let peerCode = code
        let matchId = ''
        if (destination) {
          const chosen = this.peers.find((p: SavedPeer) => p.key === destination)
          if (!chosen || chosen.origin !== host || this.selectedPeer !== destination) throw new Error('stale')
          if (!this.prefs || studioKeys(String(this.prefs.getSync('disabledStudios','[]'))).includes(destination) ||
            !studioKeys(String(this.prefs.getSync('studioKeys','[]'))).includes(destination)) throw new Error('disabled')
          issuer = await restore(destination)
          if (!issuer || issuer.workspaceKey !== destination || issuer.environmentId !== chosen.environmentId ||
            endpointOrigin(issuer.origin) !== host || issuer.environmentId === target.environmentId) throw new Error('changed')
          const accessScopes = await this.check(issuer,true)
          if (captured !== this.generation || !this.online || destination !== this.selectedPeer) return
          if (!accessScopes.includes('orchestration:read') ||
            (access !== 'read-only' && !accessScopes.includes('orchestration:operate')) ||
            (access === 'full-access' && (!accessScopes.includes('settings:write') ||
              !accessScopes.includes('source-control:write')))) throw new Error('grant')
          const issued = await issuePeerApproval(issuer,access)
          temporaryId = issued.id
          if (captured !== this.generation || !this.online || this.selectedPeer !== destination) return
          matchId = chosen.environmentId
          peerCode = issued.credential
        }
        const payload = peerDraft(target.origin,host,peerCode,access)
        if (matchId) payload.expectedEnvironmentId = matchId
        sent = true
        this.code = ''
        const linked = await taskWrite(target,'peerLinks.link',payload) as PeerResult
        if (captured !== this.generation) return
        if (!linked?.environmentId || linked.access !== access || linked.environmentId === target.environmentId) {
          throw new Error('mismatch')
        }
        if (matchId && linked.environmentId !== matchId) throw new Error('unexpected-peer')
        completed = true
        this.onLinked()
        return
      }
      if (!validateDelegation(scopes,selected) || this.selected.join(',') !== selected.join(',') ||
        this.label.trim() !== label) throw new Error('grant')
      sent = true
      const result = await issueDevicePairing(target,selected,label)
      const valid = !!result?.id && !!result.credential && !result.purpose && !result.access &&
        Date.parse(result.expiresAt) > Date.now()
      if (!valid || captured !== this.generation || !this.online) {
        if (result?.id) {
          try { await revokeDevicePairing(target,result.id) } catch (e) {}
        }
        throw new Error('invalid-response')
      }
      this.label = ''
      this.grantId = result.id
      this.expiry = result.expiresAt
      this.link = endpointOrigin(target.origin) + '/pair#token=' + encodeURIComponent(result.credential)
      this.message = '仅在本页显示，请仅让目标设备扫码。离开页面会清除二维码。'
      this.timer = setInterval(() => {
        if (!(Date.parse(this.expiry) > Date.now())) {
          this.clearLink()
          this.message = '链接已过期'
        }
      },1000)
    } catch (e) {
      if (captured !== this.generation) return
      this.allowed = false
      this.code = ''
      this.message = sent ? '无法确认服务端结果，请先返回列表刷新核对，避免重复创建' : '授权或环境已变化，请刷新后重试'
    } finally {
      if (!completed && issuer && temporaryId) {
        try { await revokeDevicePairing(issuer,temporaryId) } catch (e) {}
      }
      if (captured === this.generation) this.pending = false
    }
  }

  async revoke(): Promise<void> {
    if (this.pending || !this.grantId || !this.online) return
    const version = this.generation
    const target = this.session
    const id = this.grantId
    this.pending = true
    this.reveal = false
    try {
      const scopes = await sessionPermissions(target)
      if (version !== this.generation || !this.online || !scopes.includes('access:write') || id !== this.grantId) {
        throw new Error('grant')
      }
      const removed = await revokeDevicePairing(target,id)
      if (version !== this.generation) return
      this.clearLink()
      this.message = removed ? '链接已撤销' : '链接不再有效，请检查已授权客户端'
    } catch (e) {
      if (version === this.generation) this.message = '未确认撤销结果，请刷新已授权客户端'
    } finally {
      if (version === this.generation) this.pending = false
    }
  }

  @Builder
  pairingForm() {
    if (this.grantId) {
      Text('有效期至 ' + new Date(this.expiry).toLocaleString()).fontColor(ink).fontSize(15)
      if (this.reveal && !this.pending) {
        QRCode(this.link).width(226).height(226).color(Color.Black).backgroundColor(Color.White)
        Text(this.link).fontSize(14).fontColor(ink).copyOption(CopyOptions.InApp).privacySensitive(true)
      }
      Button(this.reveal ? '隐藏二维码' : '显示配对二维码').enabled(!this.pending)
        .onClick(() => { this.reveal = !this.reveal })
      Button('撤销此链接').enabled(!this.pending && this.online).onClick(() => {
        const id = this.grantId
        this.getUIContext().showAlertDialog({
          title:'撤销这个配对链接？',message:'未使用的配对链接将立即失效。',
          primaryButton:{value:'取消',action:() => {}},
          secondaryButton:{value:'撤销',action:() => { if (id === this.grantId) this.revoke() }}
        })
      })
    } else {
      TextInput({text:this.label,placeholder:'设备备注（可选）'}).maxLength(80).onChange((value: string) => { this.label = value })
      Button('选择标准权限').onClick(() => { this.selected = this.choices.filter((scope: string) => scope !== 'relay:configure') })
      Button('选择只读权限').onClick(() => {
        this.selected = readPairScopes.filter((scope: string) => this.choices.includes(scope))
      })
      ForEach(this.choices,(scope: string) => {
        Button(scopeLabels[scope] + (this.selected.includes(scope) ? '  ✓' : '')).fontSize(15).width('100%')
          .fontColor(this.selected.includes(scope) ? accent : ink).backgroundColor(fill)
          .onClick(() => {
            this.selected = this.selected.includes(scope) ? this.selected.filter((key: string) => key !== scope) :
              this.selected.concat([scope])
          })
      }, (scope: string) => scope)
      Button('新建配对链接').width('100%').enabled(!!this.selected.length && !this.pending)
        .onClick(() => this.confirmAction())
    }
  }

  @Builder
  linkForm() {
    ForEach(this.peers,(machine: SavedPeer) => {
      Button(machine.origin + (this.selectedPeer === machine.key ? ' ✓' : '')).width('100%')
        .fontColor(this.selectedPeer === machine.key ? accent : ink).backgroundColor(fill)
        .onClick(() => this.pickSaved(machine))
    },(machine: SavedPeer) => machine.key)
    if (this.selectedPeer) {
      Text('选中的 Studio 需要具备配对授权。确认后仅签发用于此关联的临时配对码。').fontColor(grey).fontSize(14)
      Button('改为手动输入配对码').onClick(() => this.pickSaved())
    } else {
      Text('填写另一台机器的地址，以及在那台机器上生成的配对码。当前 Studio 会使用所选权限访问对方。')
        .fontColor(grey).fontSize(14).lineHeight(21)
      TextInput({text:this.host,placeholder:'https://studio.example'}).maxLength(260)
        .onChange((value: string) => { this.host = value })
      TextInput({text:this.code,placeholder:'对端配对码'}).type(InputType.Password).maxLength(512)
        .enableAutoFill(false).onChange((value: string) => { this.code = value })
    }
    ForEach(peerLevels,(level: string,index: number) => {
      Button(peerLabels[index] + (index === this.level ? '  ✓' : '')).width('100%')
        .fontColor(index === this.level ? accent : ink).backgroundColor(fill)
        .onClick(() => { this.level = index })
    },(level: string) => level)
    Button('关联环境').width('100%').enabled(!this.pending && !!this.host.trim() && (!!this.selectedPeer || !!this.code.trim()))
      .onClick(() => this.confirmAction())
  }

  chooseMode(mode: string): void {
    if (!this.allowed || this.pending || this.mode === mode || !routingModes.includes(mode)) return
    if (mode === 'off') { this.storeChoice(mode); return }
    const captured = this.generation
    this.getUIContext().showAlertDialog({
      title:mode === 'read' ? '允许读取 PR？' : '允许读取和操作 PR？',
      message:mode === 'read' ? '允许已信任环境查询此连接的 PR 信息。' :
        '操作会使用所选环境的源码管理身份，权限可能高于来源环境。每次操作仍受服务端权限控制。',
      primaryButton:{value:'取消',action:() => {}},
      secondaryButton:{value:'允许',action:() => { if (captured === this.generation) this.storeChoice(mode) }}
    })
  }

  async storeChoice(mode: string): Promise<void> {
    if (!this.prefs || !this.online || this.pending || !routingModes.includes(mode)) return
    if (mode !== 'off' && !this.allowed) return
    const target = this.session
    const version = this.generation
    const connection = routingEndpointKey(target.environmentId || '',target.origin)
    const prefs = this.prefs
    const key = this.routingPreferenceKey()
    if (!connection) return
    this.pending = true
    this.message = ''
    this.clearPreview()
    let old = ''
    let changed = false
    try {
      if (mode !== 'off') {
        const scopes = await sessionPermissions(target)
        if (version !== this.generation || !this.online || !scopes.includes('orchestration:read') ||
          (mode === 'read-write' && !scopes.includes('source-control:write'))) throw new Error('scope')
      }
      if (version !== this.generation) return
      old = String(prefs.getSync(key,''))
      if (effectiveRouting(connection,old) !== this.mode) throw new Error('stale')
      prefs.putSync(key,JSON.stringify([connection,mode]))
      changed = true
      await prefs.flush()
      if (version !== this.generation) return
      this.mode = this.trust()
      this.message = this.mode === mode ? '已保存到本机' : '偏好已变化，请重新核对'
    } catch (e) {
      if (changed) {
        try { prefs.putSync(key,old); await prefs.flush() } catch (ignore) {}
      }
      if (version === this.generation) this.message = '未能保存 PR 路由权限，请刷新后重试'
    } finally {
      if (version === this.generation) this.pending = false
    }
  }

  clearPreview(): void {
    this.preview = ''
    this.verifiedRef = ''
    this.reviewing = false
  }

  async openReview(): Promise<void> {
    if (this.pending || !this.online || !this.canAct || !this.verifiedRef) return
    const ref = this.verifiedRef
    const version = this.generation
    this.pending = true
    try {
      const scopes = await sessionPermissions(this.session)
      if (version !== this.generation || this.verifiedRef !== ref) return
      if (this.trust() !== 'read-write' || !scopes.includes('orchestration:read') ||
        !scopes.includes('source-control:write')) throw new Error('scope')
      this.reviewing = true
    } catch (e) {
      if (version === this.generation) this.message = '请重新核对源码管理权限和路由设置'
    } finally {
      if (version === this.generation) this.pending = false
    }
  }

  openSource(url: string): void {
    if (!markdownLink(url) || !url.startsWith('https://')) {
      this.message = '未提供可打开的 HTTPS 地址'
      return
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    this.getUIContext().showAlertDialog({
      title:'打开原始页面',message:url,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'打开',action:() => {
        context.openLink(url).catch(() => { this.message = '无法打开原始页面' })
      }}
    })
  }

  async resolvePull(): Promise<void> {
    if (!this.allowed || !this.online || this.pending || this.mode === 'off') return
    const target = this.session
    const version = this.generation
    const selected = this.projectId
    const mode = this.mode
    this.pending = true
    this.clearPreview()
    this.message = '正在核对 PR 身份…'
    try {
      const ref = parsePullLink(this.address,selected)
      if (mode !== this.trust() || !this.projects.some((p: Project) => !p.archivedAt && p.id === selected)) throw new Error('trust')
      const identity: LookupIdentity = {host:ref.host,repository:ref.repository}
      const scopes = await sessionPermissions(target)
      if (version !== this.generation) return
      if (!scopes.includes('orchestration:read')) throw new Error('scope')
      const user = await studioRead(target,'pullRequests.routingIdentity',identity) as RoutingAccount
      if (version !== this.generation || this.trust() !== mode) return
      if (!user?.accountId || user.host !== ref.host) throw new Error('account')
      ref.expectedAccountId = user.accountId
      const route = await studioRead(target,'pullRequests.routing',ref) as RoutingMatch
      if (version !== this.generation || this.trust() !== mode) return
      if (!routedPreview(ref,user,route)) throw new Error('account')
      const pull = await studioRead(target,'pullRequests.preview',ref) as PullPreview
      if (version !== this.generation || this.trust() !== mode) return
      if (pull.number !== ref.number || pull.repository !== ref.repository || pull.projectId !== selected || !pull.title) {
        throw new Error('result')
      }
      if (mode === 'read-write' && scopes.includes('source-control:write')) this.verifiedRef = JSON.stringify(ref)
      this.preview = pull.title + '\n' + pull.repository + ' #' + pull.number + ' · ' + pull.state + '\n' +
        route.projectTitle + ' · ' + route.viewer
      this.message = '已通过当前环境读取 PR'
    } catch (e) {
      if (version === this.generation) this.message = '请核对 PR 地址、所选项目、当前配对和 Studio 的源码管理身份'
    } finally {
      if (version === this.generation) this.pending = false
    }
  }

  @Builder
  routingForm() {
    Text('当前 Studio · ' + this.session.origin).fontColor(ink).fontSize(15)
    Text('只信任此设备上保存的连接。更换配对服务器地址后，需重新选择。关闭时 PR 列表继续使用原环境。')
      .fontColor(grey).fontSize(14).lineHeight(21)
    ForEach(routingModes,(value: string,index: number) => {
      Button(routingTitles[index] + (this.mode === value ? '  ✓' : '')).width('100%')
        .enabled(!this.pending && !!this.prefs && (value === 'off' || this.allowed && (index !== 2 || this.canAct)))
        .backgroundColor(fill).fontColor(this.mode === value ? accent : ink).onClick(() => this.chooseMode(value))
    },(mode: string) => mode)
    if (!this.canAct) { Text('当前连接未授予源码管理写入权限。').fontColor(grey).fontSize(13) }
    if (this.mode !== 'off' && this.allowed) {
      Text('通过此连接查看 PR').fontColor(ink).fontSize(17)
      ForEach(this.projects.filter((p: Project) => !p.archivedAt),(project: Project) => {
        Button(project.title + (project.id === this.projectId ? ' ✓' : '')).fontColor(ink).backgroundColor(fill)
          .onClick(() => { this.projectId = project.id; this.clearPreview() })
      },(project: Project) => project.id)
      TextInput({text:this.address,placeholder:'https://github.com/owner/repo/pull/123'}).maxLength(512)
        .onChange((value: string) => { this.address = value; this.clearPreview() })
      Button('验证并读取 PR').enabled(!!this.projectId && !!this.address.trim() && !this.pending)
        .onClick(() => this.resolvePull())
      if (this.preview) { Text(this.preview).fontColor(ink).fontSize(15).lineHeight(23) }
      if (this.verifiedRef && this.mode === 'read-write') {
        Button('打开 PR 审阅').enabled(!this.pending && this.canAct).onClick(() => this.openReview())
      }
    }
  }

  build() {
    Column({space:10}) {
      if (this.message) { Text(this.message).fontSize(14).lineHeight(21).fontColor(grey) }
      if (this.pending) { Text('正在处理…').fontColor(grey).fontSize(14) }
      if (this.section === 'environments/routing') {
        if (this.reviewing && this.verifiedRef && this.mode === 'read-write' && this.online) {
          ReviewPanel({session:this.session,projectId:this.projectId,source:this.verifiedRef,
            close:() => { this.reviewing = false },openSource:(url: string) => this.openSource(url)})
            .width('100%').height(580)
        } else { this.routingForm() }
      } else if (this.allowed) {
        if (this.section === 'access/pair') { this.pairingForm() }
        else { this.linkForm() }
      }
      if (!this.allowed && !this.pending) {
        Button('重新检查权限').enabled(this.online).onClick(() => this.refresh())
      }
    }.width('100%').alignItems(HorizontalAlign.Start).enabled(!this.pending)
  }
}
