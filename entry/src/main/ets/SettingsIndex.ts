export class SettingsEntry {
  path: string
  title: string
  keywords: string
  constructor(path: string, title: string, keywords: string = '') {
    this.path = path
    this.title = title
    this.keywords = keywords
  }
}

export const settingsEntries: SettingsEntry[] = [
  new SettingsEntry('environments', '环境', 'Studio 连接 设备 切换 配对 扫码 cpolar 网页工作台'),
  new SettingsEntry('environments/detail', '环境详情', '环境名称 工作站 图标 置顶 地址 管理 启用 停用'),
  new SettingsEntry('environments/detail/route', '连接地址', '配对 地址 编辑 手动 HTTPS cpolar 路由 优先级'),
  new SettingsEntry('environments/status', '连接诊断', 'Studio 连接 离线 诊断 重试 复制 协议'),
  new SettingsEntry('environments/linked', '关联环境', '机器 代理 链接 状态'),
  new SettingsEntry('environments/linked/add', '添加关联环境', '服务器 配对码 授权 机器'),
  new SettingsEntry('environments/routing', 'PR 路由', '仓库 环境 信任 访问 拉取请求'),
  new SettingsEntry('access', '共享', '配对 设备 访问'),
  new SettingsEntry('access/clients', '已授权客户端', '设备 会话 登录 共享 配对 权限 列表'),
  new SettingsEntry('access/pair', '新建配对链接', '链接 二维码 其他客户端 一次性 共享 权限'),
  new SettingsEntry('access/permissions', '我的权限', '当前配对 权限 查看 诊断 文件 终端'),
  new SettingsEntry('notifications', '通知', '工作提醒 系统通知'),
  new SettingsEntry('general', '通用', '分组 侧栏 项目'),
  new SettingsEntry('general/language', '语言', 'Language 通用 翻译 界面 系统'),
  new SettingsEntry('appearance', '外观', '深色 浅色 跟随系统 布局 宽度 分栏'),
  new SettingsEntry('rows', '会话行', '行高 密度'),
  new SettingsEntry('navigation', '导航标签', '顺序 隐藏 排序 重置 PR 问题 聊天 用量'),
  new SettingsEntry('chat', '聊天偏好', '运行中 排队 引导 会话位置 打开 追问'),
  new SettingsEntry('diffs', '差异', '文件 修改 显示 折叠'),
  new SettingsEntry('keyboard', '键盘', '系统输入法'),
  new SettingsEntry('voice', '语音', '语音识别 环境'),
  new SettingsEntry('voice/advanced', '高级', '语音 转录模型 加速'),
  new SettingsEntry('voice/advanced/models', '转录模型', 'Studio 语音 语言 下载 目录 搜索'),
  new SettingsEntry('providers', '提供商', 'Studio 目录 命令 刷新'),
  new SettingsEntry('providers/environments', '账号与环境', '提供商 原生会话 Studio 版本 登录'),
  new SettingsEntry('providers/models', '模型目录', '提供商 查找 模型 ID'),
  new SettingsEntry('providers/text', '文本生成器', '服务 模型 API'),
  new SettingsEntry('threads/server', '环境会话偏好', '运行权限 工作目录 自动整理 浏览器 代理行为'),
  new SettingsEntry('threads', '会话', '默认模型'),
  new SettingsEntry('scheduled', '定时任务', 'scheduled 新增 编辑 分支 目标 模型 计划'),
  new SettingsEntry('tasks', '工作流', '运行 详情'),
  new SettingsEntry('tools', '工具', 'MCP 网关'),
  new SettingsEntry('tools/servers', '服务器详情', '服务器 明细 网关 状态'),
  new SettingsEntry('projects', '项目', '项目位置 目录 默认模型 会话列表'),
  new SettingsEntry('code', '源代码管理与问题', 'Git 托管 事项 跟踪器'),
  new SettingsEntry('code/hosts', '托管服务与版本控制', 'Git GitHub GitLab 登录 CLI'),
  new SettingsEntry('code/issues', '问题跟踪器', 'Jira Linear 连接 工作区'),
  new SettingsEntry('code/models', '写作模型', '生成 提交信息 代码审查 模型'),
  new SettingsEntry('worktrees', '工作树', '目录 分支 检出 子模块'),
  new SettingsEntry('maintenance', '维护', '反馈 休眠 自动更新'),
  new SettingsEntry('labs', '实验室', '工作流 会话组 实验'),
  new SettingsEntry('usage', '用量与限额', '费用 订阅'),
  new SettingsEntry('about', '关于', '版本 T3 Pocket'),
  new SettingsEntry('about/storage', '客户端存储', '关于 离线 缓存 清理'),
  new SettingsEntry('about/diagnostics', '诊断', '关于 协议 版本 Studio 地址'),
  new SettingsEntry('about/diagnostics/trace', '追踪统计', '诊断 失败 慢请求 记录'),
  new SettingsEntry('about/licenses', '开源许可', '关于 许可证 MIT'),
  new SettingsEntry('about/licenses/t3', 'T3 Code', 'MIT T3 Tools'),
  new SettingsEntry('about/legal', '法律信息', '关于 法律条款 隐私'),
  new SettingsEntry('archive', '归档', '恢复会话')
]

export function settingsTitle(page: string): string {
  const match = settingsEntries.find((entry: SettingsEntry) => entry.path === page)
  return match ? match.title : '设置'
}

export function settingsResults(page: string, query: string): SettingsEntry[] {
  const needle = query.trim().toLowerCase()
  return settingsEntries.filter((entry: SettingsEntry) => {
    if (!page && needle) return (entry.title + ' ' + entry.keywords).toLowerCase().includes(needle)
    return entry.path.split('/').slice(0,-1).join('/') === page
  })
}

export function threadCacheKeys(keys: string[]): string[] {
  return keys.filter((key: string) => key.startsWith('cached:') && key.length > 7)
}

export const navigationDefaults: string[] = ['threads', 'pullRequests', 'issues', 'usage']

// A single preference keeps moves and visibility changes together when saved.
export function navigationOrder(config: string): string[] {
  const saved = config.split('|')[0].split(',')
  const tabs = saved.filter((tab: string) => navigationDefaults.includes(tab)).concat(navigationDefaults)
  return tabs.filter((tab: string, index: number) => tabs.indexOf(tab) === index)
}

export function hiddenTabs(config: string): string[] {
  const hidden = (config.split('|')[1] || '').split(',')
  return hidden.filter((tab: string, index: number) => tab !== 'threads' && navigationDefaults.includes(tab) &&
    hidden.indexOf(tab) === index)
}

export function moveTab(config: string, tab: string, delta: number): string {
  const tabs = navigationOrder(config)
  const index = tabs.indexOf(tab)
  if (index < 0 || !Number.isInteger(delta)) return config
  tabs.splice(index, 1)
  tabs.splice(Math.max(0, Math.min(tabs.length, index + delta)), 0, tab)
  return tabs.join(',') + '|' + hiddenTabs(config).join(',')
}

export function toggleTab(config: string, tab: string): string {
  if (tab === 'threads' || !navigationDefaults.includes(tab)) return config
  const hidden = hiddenTabs(config)
  const index = hidden.indexOf(tab)
  if (index < 0) hidden.push(tab)
  else hidden.splice(index, 1)
  return navigationOrder(config).join(',') + '|' + hidden.join(',')
}

export function navigationSlots(config: string, last: string, pulls: boolean, issues: boolean): string[] {
  const hidden = hiddenTabs(config)
  const enabled = navigationOrder(config).filter((tab: string) => !hidden.includes(tab))
  // Keep one shared project icon, disabled by the caller if neither capability is available.
  const canShowIssues = issues && !hidden.includes('issues')
  const useIssues = canShowIssues && (last === 'issues' || !pulls || hidden.includes('pullRequests'))
  const excluded = useIssues ? 'pullRequests' : 'issues'
  if (hidden.includes('pullRequests') && !canShowIssues) return enabled.filter((tab: string) => tab !== 'issues')
  return enabled.filter((tab: string) => tab !== excluded)
}

// The mobile tab registry includes four entries. The experiments-only workflows
// tab does not count until registered in the workspace tab list.
export function navigationEditable(registrations: number = navigationDefaults.length): boolean {
  return registrations > 4
}

export function preferenceTabs(config: string): string[] {
  const tabs = navigationOrder(config)
  return navigationEditable() ? tabs : tabs.filter((tab: string) => tab !== 'threads')
}

interface StudioRepositoryOrigin { canonicalKey: string }
interface StudioRepository { canonicalKey: string; rootPath?: string; origin?: StudioRepositoryOrigin | null }
interface GroupInput {
  id: string
  title: string
  workspaceRoot?: string
  archivedAt?: string
  repositoryIdentity?: StudioRepository | null
}

export class ProjectScope {
  id: string
  title: string
  members: string[]
  isRoot: boolean
  constructor(project: GroupInput, root: boolean) {
    this.id = project.id
    this.title = project.title
    this.members = [project.id]
    this.isRoot = root
  }
}

export function groupingMode(value: string): string {
  return value === 'repository_path' || value === 'separate' ? value : 'repository'
}

function comparablePath(input: string): string {
  const path = input.trim()
  if (!path) return ''
  const windows = /^[a-zA-Z]:[\\/]/.test(path) || path.startsWith('\\\\')
  if (!windows) return path.replace(/\/+$/, '') || '/'
  const normalized = path.replace(/\//g,'\\').toLowerCase()
  if (/^[a-z]:\\+$/.test(normalized)) return normalized.slice(0,3)
  return normalized.replace(/\\+$/,'')
}

function repositoryFolder(input: GroupInput): string {
  const workspace = comparablePath(input.workspaceRoot || '')
  let origin = input.repositoryIdentity?.rootPath?.trim() || ''
  if (workspace.startsWith('\\\\') && /^\/\/[^/]+\/[^/]+/.test(origin)) origin = '\\\\' + origin.slice(2)
  const root = comparablePath(origin)
  if (!workspace || !root) return ''
  const separator = root.includes('\\') ? '\\' : '/'
  const base = root.endsWith(separator) ? root : root + separator
  if (workspace === root) return '.'
  if (!workspace.startsWith(base)) return ''
  const folder = workspace.slice(base.length)
  return separator === '\\' ? folder.replace(/\\/g,'/') : folder
}

// Only combine the server's canonical repository identities. Repository labels, folder
// names and checkout paths alone cannot establish that two repositories are the same.
export function projectScopes(projects: GroupInput[], mode: string): ProjectScope[] {
  const byKey = new Map<string,ProjectScope>()
  const result: ProjectScope[] = []
  for (const project of projects) {
    if (project.archivedAt || !project.id) continue
    const identity = project.repositoryIdentity
    const canonical = (identity?.origin?.canonicalKey ?? identity?.canonicalKey ?? '').trim()
    const folder = repositoryFolder(project)
    const checkout = comparablePath(project.workspaceRoot || '')
    let key = 'id:' + project.id
    if (groupingMode(mode) !== 'separate' && canonical && !canonical.includes('\u0000')) {
      key = 'repository:' + canonical + '\u0000' + (mode === 'repository_path' && folder !== '.' ? folder : '')
    } else if (checkout) key = 'checkout:' + checkout
    const existing = byKey.get(key)
    if (!existing) {
      const scope = new ProjectScope(project,folder === '.')
      byKey.set(key,scope)
      result.push(scope)
    } else {
      if (!existing.members.includes(project.id)) existing.members.push(project.id)
      if (folder === '.' && !existing.isRoot) {
        existing.id = project.id
        existing.title = project.title
        existing.isRoot = true
      }
    }
  }
  return result
}

export function activeProjectScope(projects: GroupInput[], mode: string, filterId: string): ProjectScope | undefined {
  if (!filterId) return undefined
  return projectScopes(projects,mode).find((scope: ProjectScope) => scope.members.includes(filterId))
}

export function scopeName(scope: ProjectScope): string {
  return scope.title + (scope.members.length > 1 ? ' · ' + scope.members.length + ' 个项目' : '')
}
