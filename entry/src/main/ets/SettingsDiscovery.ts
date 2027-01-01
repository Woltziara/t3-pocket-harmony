// Keep only display fields. Credentials, addresses of linked hosts, requests and prompts never become row data.
export class DiscoveryItem {
  title: string
  note: string
  details: string[]
  action: string
  identifier: string
  providerCode: string = ''
  choices: DiscoveryItem[] = []
  favorite?: boolean
  hidden?: boolean
  constructor(title: string, note: string = '', details: string[] = [], action: string = '', identifier: string = '') {
    this.title = title
    this.note = note
    this.details = details
    this.action = action
    this.identifier = identifier
  }
}

interface NoneOrSome { value?: string }
interface DiscoveryAuth { status: string; account?: NoneOrSome; host?: NoneOrSome }
interface Host {
  label: string
  kind: string
  status: string
  version?: NoneOrSome
  auth?: DiscoveryAuth
}
interface Hosts { versionControlSystems: Host[]; sourceControlProviders: Host[] }
interface IssueScope { name: string }
interface Tracker { tracker: string; displayName: string; connected: boolean; account: string | null; scopes: IssueScope[] }
interface Trackers { trackers: Tracker[]; accounts?: Tracker[] }
interface Peer { label: string; access: string; status: string; linkedAt: string; expiresAt: string }
interface Peers { links: Peer[] }
interface GrantClient { label?: string; deviceType: string; os?: string }
interface SavedClient {
  client: GrantClient
  current: boolean
  connected: boolean
  issuedAt: string
  expiresAt: string
  lastConnectedAt?: string | null
  permissions?: string[]
  scopes?: string[]
}
interface PairingGrant { label?: string; expiresAt: string; createdAt: string; scopes?: string[] }
interface AccessData { clientSessions: SavedClient[]; pairingLinks: PairingGrant[] }
interface AccessFrame { type: string; payload: AccessData }
interface SessionRow { title: string | null; updatedAt: string | null; importedThreadId: string | null; nativeHistoryPending?: boolean }
export interface ImportedSessions { sessions: SessionRow[]; nextCursor?: string | null; longNextCursor?: string }
interface ToolModel { id: string; name: string }
interface ToolModels { models: ToolModel[] }
interface Diagnostics { readAt: string; recordCount: number; parseErrorCount: number; failureCount: number; slowSpanCount: number }
interface DefaultModel { model: string; instanceId: string }
interface TextGenerator { label?: string; kind: string; enabled: boolean }
interface SavedModel { provider: string; model: string }
interface VisibilityChange extends SavedModel { hidden: boolean }
interface FavoriteChange extends SavedModel { favorite: boolean }
interface VisibilityUpdate { setModelsHidden: VisibilityChange[] }
interface FavoriteUpdate { setModelFavorites: FavoriteChange[] }
interface ModelPayload { patch: VisibilityUpdate | FavoriteUpdate }
interface ProviderPreferences { hiddenModels: string[] }
interface SelectionPayload { patch: Record<string,DefaultModel> }
interface SourceSettings {
  defaultModelSelection?: DefaultModel
  fallbackModelSelection?: DefaultModel
  favorites?: SavedModel[] | null
  providerModelPreferences?: Record<string,ProviderPreferences> | null
  defaultRuntimeMode?: string
  defaultThreadEnvMode?: string
  worktreesDirectory?: string
  fastWorktreeCheckout?: boolean
  newWorktreesStartFromOrigin?: boolean
  worktreeSubmodules?: string | null
  threadGroupsEnabled?: boolean
  workflowsEnabled?: boolean
  responseStreamingMode?: string
  sidebarAutoSettleAfterDays?: number | null
  sidebarAutoSettleOnMerge?: boolean
  sidebarAutoSettleKeepPullRequests?: boolean
  agentFeedback?: FeedbackMode
  speechModelId?: string
  speechAcceleration?: string
  speechModelUnloadTimeout?: string
  textGenerationModelSelection?: DefaultModel
  sourceControlWriterModelSelection?: DefaultModel
  reviewGuideModelSelection?: DefaultModel
  enabledAgentBrowserAccess?: boolean
  enableAgentBrowserAccess?: boolean
  enableAgentDeviceAccess?: boolean
  keepAwakeWhileAgentsWork?: boolean
  continueThreadsAfterServerUpdate?: boolean
  autoUpdateProviders?: boolean
  enableProviderUpdateChecks?: boolean
  promptSuggestionsEnabled?: boolean
  backgroundCompactionEnabled?: boolean
  textGenerators?: Record<string, TextGenerator>
}
interface FeedbackMode { mode?: string }
interface AccountAuth { status: string }
interface CliSessions { canList: boolean; canLoad?: boolean; canDelete?: boolean }
interface CatalogModel {
  aliases?: string[]
  slug: string; name: string; isLegacy?: boolean; isDefault?: boolean
  supportsAudioInput?: boolean; supportsTextGeneration?: boolean; isCustom?: boolean
}
interface Provider {
  availability?: string
  supportsTextGeneration?: boolean
  investigatesCheckout?: boolean
  instanceId: string
  displayName?: string
  driver: string
  enabled: boolean
  installed: boolean
  version?: string | null
  status: string
  auth?: AccountAuth
  models: CatalogModel[]
  nativeSessions?: CliSessions
  supportedRuntimeModes?: string[]
  modelsIncomplete?: boolean
}
interface ManagementPolicy { lockedSettings: string[] }
interface SettingCapabilities { threadGroups?: boolean; fastWorktreeCheckout?: boolean }
interface Profile {
  managedPolicy?: ManagementPolicy
  providers: Provider[]
  settings: SourceSettings
  environment: EnvironmentSummary
}
interface EnvironmentSummary { capabilities?: SettingCapabilities; label: string; environmentId: string; serverVersion?: string }
interface McpServerSummary { name: string; signIn: string; unavailable?: string }
interface McpResult { enabled: boolean; servers: McpServerSummary[] }

const fieldNames: Record<string,string> = {
  defaultRuntimeMode:'新会话的执行权限', defaultThreadEnvMode:'新会话的工作目录', responseStreamingMode:'回复显示方式',
  sidebarAutoSettleAfterDays:'自动收起天数', sidebarAutoSettleOnMerge:'合并后收起', sidebarAutoSettleKeepPullRequests:'保留有关联 PR 的会话',
  promptSuggestionsEnabled:'建议后续提示词', enableAgentBrowserAccess:'代理浏览器权限', enableAgentDeviceAccess:'代理设备权限',
  worktreesDirectory:'工作树目录', fastWorktreeCheckout:'快速检出', newWorktreesStartFromOrigin:'新工作树从远端检出',
  worktreeSubmodules:'子模块', threadGroupsEnabled:'会话分组', workflowsEnabled:'工作流',
  backgroundCompactionEnabled:'后台压缩上下文', keepAwakeWhileAgentsWork:'代理运行时防止睡眠',
  continueThreadsAfterServerUpdate:'更新后继续会话', autoUpdateProviders:'自动更新提供商',
  enableProviderUpdateChecks:'检测提供商更新', speechModelId:'当前转录模型', speechAcceleration:'硬件加速',
  speechModelUnloadTimeout:'空闲卸载时间'
}

export function settingString(value: string | boolean | number | null | undefined): string {
  if (value === true) return '已开启'
  if (value === false) return '已关闭'
  if (value === undefined) return '未报告'
  if (value === null || value === '') return '未设置'
  return String(value)
}

interface TogglePayload { patch: Record<string,boolean> }

const switchFields: string[] = [
  'promptSuggestionsEnabled','newWorktreesStartFromOrigin','fastWorktreeCheckout','keepAwakeWhileAgentsWork',
  'enableProviderUpdateChecks','continueThreadsAfterServerUpdate','threadGroupsEnabled','backgroundCompactionEnabled'
]

function editableField(profile: Profile, field: string): boolean {
  if (!switchFields.includes(field)) return false
  if (field === 'threadGroupsEnabled' && !profile.environment.capabilities?.threadGroups) return false
  if (field === 'fastWorktreeCheckout' && !profile.environment.capabilities?.fastWorktreeCheckout) return false
  return policyAllows(profile,field)
}

function policyAllows(profile: Profile, field: string): boolean {
  const policy = profile.managedPolicy
  if (!policy) return true
  return Array.isArray(policy.lockedSettings) && !policy.lockedSettings.some((path: string) =>
    path === field || path.startsWith(field + '.') || field.startsWith(path + '.'))
}

export function switchPayload(profileData: Object, page: string, environmentId: string, scopes: string[],
  field: string, current: boolean): TogglePayload {
  if (!scopes.includes('settings:write') || !scopes.includes('orchestration:read')) throw new Error('scope')
  const row = catalogEntries(profileData,page,environmentId).find((item: DiscoveryItem) =>
    item.identifier === field && item.action === 'toggle')
  if (!row || row.note !== settingString(current)) throw new Error('stale')
  const patch: Record<string,boolean> = {}
  patch[field] = !current
  return { patch:patch }
}

function favoriteSlugs(provider: Provider, favorites: SavedModel[], slug: string): string[] {
  const keys: string[] = [slug]
  for (const item of favorites) {
    if (item.provider !== provider.instanceId || keys.includes(item.model)) continue
    if (provider.models.some((m: CatalogModel) => m.slug === item.model)) continue
    const resolved = provider.models.find((m: CatalogModel) => m.aliases?.includes(item.model))
    if (resolved?.slug === slug) keys.push(item.model)
  }
  return keys
}

function modelControls(profile: Profile, provider: Provider, row: DiscoveryItem): void {
  const code = provider.instanceId
  if (!code || !row.identifier || !provider.enabled) return
  const prefs = profile.settings.providerModelPreferences
  const favorites = profile.settings.favorites
  if (prefs && policyAllows(profile,'providerModelPreferences.' + code)) {
    const entry = prefs[code]
    if (entry === undefined || Array.isArray(entry.hiddenModels)) {
      row.hidden = entry?.hiddenModels?.includes(row.identifier) === true
      row.details.push('模型列表 · ' + (row.hidden ? '隐藏' : '可见'))
    }
  }
  if (Array.isArray(favorites) && policyAllows(profile,'favorites')) {
    const keys = favoriteSlugs(provider,favorites,row.identifier)
    row.favorite = favorites.some((item: SavedModel) => item.provider === code && keys.includes(item.model))
    row.details.push('收藏 · ' + settingString(row.favorite))
  }
  if (row.hidden !== undefined || row.favorite !== undefined) {
    row.action = 'model'
    row.providerCode = code
  }
}

export function modelPayload(data: Object, page: string, environmentId: string, grants: string[], row: DiscoveryItem,
  favorite: boolean): ModelPayload {
  if (page !== 'providers/models' || !grants.includes('settings:write') || !grants.includes('orchestration:read')) {
    throw new Error('scope')
  }
  const item = catalogEntries(data,page,environmentId).find((candidate: DiscoveryItem) =>
    candidate.action === 'model' && candidate.identifier === row.identifier && candidate.providerCode === row.providerCode)
  if (!item || item.favorite !== row.favorite || item.hidden !== row.hidden) throw new Error('stale')
  const provider = row.providerCode
  const model = row.identifier
  if (favorite && item.favorite !== undefined) {
    const profile = data as Profile
    const instance = profile.providers.find((candidate: Provider) => candidate.instanceId === provider)
    if (!instance) throw new Error('stale')
    const keys = item.favorite ? favoriteSlugs(instance,profile.settings.favorites ?? [],model) : [model]
    const changes: FavoriteChange[] = []
    for (const slug of keys) changes.push({provider:provider,model:slug,favorite:!item.favorite})
    const change: FavoriteUpdate = {setModelFavorites:changes}
    return {patch:change}
  }
  if (!favorite && item.hidden !== undefined) {
    const change: VisibilityUpdate = {setModelsHidden:[{provider:provider,model:model,hidden:!item.hidden}]}
    return {patch:change}
  }
  throw new Error('policy')
}

function modelSetting(profile: Profile, key: string, title: string, saved?: DefaultModel): DiscoveryItem {
  const current = saved ? saved.instanceId + ' · ' + saved.model : '未设置'
  const entry = new DiscoveryItem(title,current,[], '',key)
  if (!policyAllows(profile,key)) return entry
  for (const candidate of profile.providers) {
    if (!candidate.enabled || !candidate.installed || candidate.auth?.status === 'unauthenticated' ||
      candidate.availability === 'unavailable' || !Array.isArray(candidate.models)) continue
    if (key === 'reviewGuideModelSelection' && candidate.investigatesCheckout === false) continue
    if (key !== 'defaultModelSelection' && key !== 'fallbackModelSelection' &&
      candidate.supportsTextGeneration === false) continue
    for (const model of candidate.models) {
      if (!model.slug || (key !== 'defaultModelSelection' && key !== 'fallbackModelSelection' &&
          model.supportsTextGeneration === false)) continue
      const item = new DiscoveryItem(model.name || model.slug,candidate.instanceId + ' · ' + model.slug,[],'',model.slug)
      item.providerCode = candidate.instanceId
      entry.choices.push(item)
    }
  }
  if (entry.choices.length) entry.action = 'selection'
  return entry
}

export function selectionPayload(data: Object, page: string, environmentId: string, scopes: string[],
  row: DiscoveryItem, option: DiscoveryItem): SelectionPayload {
  if (!scopes.includes('settings:write') || !scopes.includes('orchestration:read')) throw new Error('scope')
  const latest = catalogEntries(data,page,environmentId).find((item: DiscoveryItem) =>
    item.action === 'selection' && item.identifier === row.identifier && item.note === row.note)
  if (!latest || !latest.choices.some((item: DiscoveryItem) =>
    item.providerCode === option.providerCode && item.identifier === option.identifier)) throw new Error('stale')
  const patch: Record<string,DefaultModel> = {}
  patch[latest.identifier] = {instanceId:option.providerCode,model:option.identifier}
  return {patch:patch}
}

export function catalogEntries(data: Object, page: string, environmentId: string): DiscoveryItem[] {
  const profile = data as Profile
  if (profile.environment?.environmentId !== environmentId || !environmentId || !Array.isArray(profile.providers)) {
    throw new Error('wrong-environment')
  }
  const settings = profile.settings
  const result: DiscoveryItem[] = []
  if (page === 'providers' || page === 'providers/environments' || page === 'providers/models') {
    for (const provider of profile.providers) {
      const label = provider.displayName || provider.instanceId
      const models = Array.isArray(provider.models) ? provider.models : []
      const code = provider.instanceId
      if (page === 'providers/models') {
        for (const model of models) {
          const modelRow = new DiscoveryItem(model.name || model.slug, label + ' · ' + model.slug, [
            'ID · ' + model.slug, '提供商 · ' + code, '默认模型 · ' + settingString(model.isDefault),
            '自定义 · ' + settingString(model.isCustom), '旧版 · ' + settingString(model.isLegacy),
            '音频输入 · ' + settingString(model.supportsAudioInput),
            '文本生成 · ' + settingString(model.supportsTextGeneration)
          ], '', model.slug)
          modelControls(profile,provider,modelRow)
          result.push(modelRow)
        }
      } else {
        result.push(new DiscoveryItem(label, (profile.environment.label || 'Studio') + ' · ' + provider.status, [
          '实例 · ' + code, '驱动 · ' + provider.driver, '版本 · ' + (provider.version || '未知'),
          '启用 · ' + settingString(provider.enabled),'已安装 · ' + settingString(provider.installed),
          '登录 · ' + (provider.auth?.status || '未知'), '模型 · ' + models.length + (provider.modelsIncomplete ? '（部分）' : ''),
          '运行模式 · ' + (provider.supportedRuntimeModes?.join('、') || '未报告')
        ], provider.nativeSessions?.canList ? 'sessions' : '', code))
      }
    }
    return result
  }
  if (!settings || typeof settings !== 'object') throw new Error('missing-settings')
  if (page === 'providers/text') {
    const generators = settings.textGenerators
    if (!generators) return []
    for (const id of Object.keys(generators)) {
      const generator = generators[id]
      if (!generator || !generator.kind) continue
      result.push(new DiscoveryItem(generator.label || id, generator.kind + ' · ' + (generator.enabled ? '已启用' : '已关闭'),
        ['ID · ' + id], generator.enabled ? 'generatorModels' : '', id))
    }
    return result
  }
  if (page === 'code/models') {
    result.push(modelSetting(profile,'sourceControlWriterModelSelection','提交和 PR 文案',settings.sourceControlWriterModelSelection))
    result.push(modelSetting(profile,'reviewGuideModelSelection','评审指南',settings.reviewGuideModelSelection))
    return result
  }
  if (page === 'threads/server') {
    result.push(modelSetting(profile,'defaultModelSelection','默认模型',settings.defaultModelSelection))
    result.push(modelSetting(profile,'fallbackModelSelection','备用模型',settings.fallbackModelSelection))
    result.push(modelSetting(profile,'textGenerationModelSelection','文本生成',settings.textGenerationModelSelection))
  }
  let fields: string[] = []
  if (page === 'worktrees') fields = ['worktreesDirectory','newWorktreesStartFromOrigin','fastWorktreeCheckout','worktreeSubmodules']
  if (page === 'threads/server') fields = ['defaultRuntimeMode','defaultThreadEnvMode','responseStreamingMode',
    'sidebarAutoSettleAfterDays','sidebarAutoSettleOnMerge','sidebarAutoSettleKeepPullRequests','promptSuggestionsEnabled',
    'enableAgentBrowserAccess','enableAgentDeviceAccess']
  if (page === 'labs') fields = ['threadGroupsEnabled','workflowsEnabled','backgroundCompactionEnabled']
  if (page === 'maintenance') fields = ['enableProviderUpdateChecks','autoUpdateProviders','continueThreadsAfterServerUpdate','keepAwakeWhileAgentsWork']
  if (page === 'voice/advanced') fields = ['speechModelId','speechAcceleration','speechModelUnloadTimeout']
  const values = settings as Object as Record<string,string | boolean | number | null>
  for (const field of fields) {
    const value = values[field]
    if (typeof value === 'boolean' && editableField(profile,field)) {
      result.push(new DiscoveryItem(fieldNames[field],settingString(value),[],'toggle',field))
    } else if (typeof value !== 'object' && value !== undefined) {
      result.push(new DiscoveryItem(fieldNames[field],settingString(value)))
    }
  }
  if (page === 'maintenance' && settings.agentFeedback?.mode) {
    result.push(new DiscoveryItem('代理反馈',settings.agentFeedback.mode))
  }
  return result
}

export function discoveryScope(page: string): string {
  if (page === 'access/clients' || page === 'environments/linked') return 'access:read'
  if (page === 'about/diagnostics/trace') return 'diagnostics:read'
  return 'orchestration:read'
}

export function discoveryMethod(page: string): string {
  if (page === 'access/clients') return 'subscribeAuthAccess'
  if (page === 'environments/linked') return 'peerLinks.list'
  if (page === 'code/hosts') return 'server.discoverSourceControl'
  if (page === 'code/issues') return 'issueTrackers.list'
  if (page === 'about/diagnostics/trace') return 'server.getTraceDiagnostics'
  if (page === 'tools/servers') return 'mcpGateway.servers'
  return 'server.getConfig'
}

export function sharingItems(frame: Object): DiscoveryItem[] {
  const snapshot = frame as AccessFrame
  if (snapshot.type !== 'snapshot' || !Array.isArray(snapshot.payload?.clientSessions)) throw new Error('no-snapshot')
  const entries: DiscoveryItem[] = []
  for (const session of snapshot.payload.clientSessions) {
    const client = session.client
    const title = client?.label || client?.os || client?.deviceType || '未命名设备'
    const scopes = session.permissions ?? session.scopes ?? []
    entries.push(new DiscoveryItem(title + (session.current ? ' · 当前设备' : ''), session.connected ? '在线' : '离线', [
      '平台 · ' + (client?.os || client?.deviceType || '未知'), '签发 · ' + session.issuedAt, '到期 · ' + session.expiresAt,
      '最近连接 · ' + (session.lastConnectedAt || '无记录'), '权限 · ' + scopes.join('、')
    ]))
  }
  for (const link of snapshot.payload.pairingLinks ?? []) {
    if (Date.parse(link.expiresAt) > Date.now()) {
      entries.push(new DiscoveryItem(link.label || '配对链接','等待配对',['创建 · ' + link.createdAt, '到期 · ' + link.expiresAt]))
    }
  }
  return entries
}

export function hostItems(source: Object): DiscoveryItem[] {
  const result: DiscoveryItem[] = []
  const data = source as Hosts
  if (!Array.isArray(data.versionControlSystems) || !Array.isArray(data.sourceControlProviders)) {
    throw new Error('invalid-source')
  }
  for (const row of data.versionControlSystems.concat(data.sourceControlProviders)) {
    const active = row.auth?.status
    const label = row.status === 'available' ? '可用' : '未安装'
    result.push(new DiscoveryItem(row.label, label + (active ? ' · ' + active : ''),[
      '类型 · ' + row.kind, '版本 · ' + (row.version?.value || '未报告'),
      '站点 · ' + (row.auth?.host?.value || '未报告'), '账号 · ' + (row.auth?.account?.value || '未报告')
    ]))
  }
  return result
}

export function trackerItems(source: Object): DiscoveryItem[] {
  const listing = source as Trackers
  if (!Array.isArray(listing.trackers)) throw new Error('invalid-issues')
  const result: DiscoveryItem[] = []
  for (const item of listing.trackers.concat(listing.accounts ?? [])) {
    const state = !item.connected ? '未连接' : item.account ? '已连接' : '凭据不可用'
    const details = ['账号 · ' + (item.account || '未登录')]
    for (const scope of item.scopes ?? []) details.push(scope.name)
    result.push(new DiscoveryItem(item.displayName, state + ' · ' + (item.scopes ?? []).length + ' 个范围', details))
  }
  return result
}

export function linkedItems(source: Object): DiscoveryItem[] {
  const listing = source as Peers
  if (!Array.isArray(listing.links)) throw new Error('invalid-links')
  return listing.links.map((link: Peer) => new DiscoveryItem(link.label,link.status,[
    '链接时间 · ' + link.linkedAt, '失效时间 · ' + link.expiresAt, '代理访问 · ' + link.access
  ]))
}

export function toolsItems(source: Object): DiscoveryItem[] {
  const data = source as McpResult
  if (!Array.isArray(data.servers)) throw new Error('invalid-gateway')
  return data.servers.map((row: McpServerSummary) => new DiscoveryItem(row.name,
    row.unavailable ? '不可用' : row.signIn, ['MCP 网关 · ' + (data.enabled ? '已启用' : '未启用'),
      '登录状态 · ' + row.signIn, '可用状态 · ' + (row.unavailable ? '不可用' : '可用')]))
}

export function diagnosticItems(source: Object): DiscoveryItem[] {
  const report = source as Diagnostics
  if (!Number.isSafeInteger(report.recordCount)) throw new Error('invalid-diagnostics')
  return [
    new DiscoveryItem('读取时间',report.readAt),
    new DiscoveryItem('记录数量',String(report.recordCount)),
    new DiscoveryItem('失败',String(report.failureCount)),
    new DiscoveryItem('慢请求',String(report.slowSpanCount)),
    new DiscoveryItem('解析错误',String(report.parseErrorCount))
  ]
}

export function generatorItems(source: Object): DiscoveryItem[] {
  const listing = source as ToolModels
  if (!Array.isArray(listing.models)) throw new Error('invalid-models')
  return listing.models.map((m: ToolModel) => new DiscoveryItem(m.name, m.id, [], '', m.id))
}

export function discoveryItems(source: Object, page: string, env: string): DiscoveryItem[] {
  if (page === 'voice/advanced/models') return speechItems(source)
  if (page === 'access/clients') return sharingItems(source)
  if (page === 'code/hosts') return hostItems(source)
  if (page === 'code/issues') return trackerItems(source)
  if (page === 'environments/linked') return linkedItems(source)
  if (page === 'tools/servers') return toolsItems(source)
  if (page === 'about/diagnostics/trace') return diagnosticItems(source)
  return catalogEntries(source,page,env)
}

export function discoverySection(section: string): boolean {
  return ['environments/linked','access/clients','providers/environments','providers/models','providers/text',
    'threads/server','voice/advanced','voice/advanced/models','code/hosts','code/issues','code/models','worktrees','maintenance',
    'labs','tools/servers','about/diagnostics/trace'].includes(section)
}

interface SpeechDeviceModel {
  id: string
  name: string
  languages: string[]
  size: number
  active: boolean
  recommended: boolean
  supportsStreaming: boolean
  supportsTranslation: boolean
  state: string
}
interface SpeechList { models: SpeechDeviceModel[] }

export function speechItems(value: Object): DiscoveryItem[] {
  const listing = value as SpeechList
  if (!Array.isArray(listing.models)) throw new Error('invalid-speech-model-list')
  const states: Record<string,string> = {
    downloadable:'可下载', downloading:'正在下载', verifying:'正在校验', installed:'已安装'
  }
  return listing.models.map((item: SpeechDeviceModel) => {
    const status = item.active ? '使用中' : (states[item.state] || '未报告')
    const size = Number.isFinite(item.size) && item.size > 0 ? ' · ' + Math.round(item.size / 1048576) + ' MiB' : ''
    return new DiscoveryItem(item.name, status + size + (item.recommended ? ' · 推荐' : ''), [
      '模型标识 · ' + item.id, '语言 · ' + (item.languages?.join('、') || '未报告'),
      '流式转录 · ' + settingString(item.supportsStreaming), '翻译 · ' + settingString(item.supportsTranslation)
    ],'',item.id)
  })
}
