export interface Pairing { origin: string; code: string }
export interface Session { origin: string; token: string }
export interface Grant { access_token: string; token_type: string }
export interface Model { instanceId: string; model: string }
export interface Project { id: string; title: string; workspaceRoot?: string; defaultModelSelection?: Model; archivedAt?: string }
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
export interface Thread {
  id: string; projectId: string; title: string; status: string; updatedAt: string
  modelSelection: Model; latestVisibleMessage?: Preview; activeRunId?: string
  pendingRuntimeRequest?: Object; lastError?: string; deletedAt?: string; archivedAt?: string
}
export interface Shell { projects: Project[]; threads: Thread[] }
export interface Message { type: string; messageId: string; text: string; streaming?: boolean; attachments?: PhotoInfo[] }
interface Row { item: Message }
interface Projection { visibleTurnItems: Row[] }
export interface History { threadId?: string; items?: Row[]; projection?: Projection; hasMoreHistory?: boolean }
interface Mode { type: string; targetRunId?: string }
export interface Command {
  type: string; commandId: string; threadId: string; createdBy: string; creationSource: string
  messageId?: string; text?: string; attachments?: Object[]; dispatchMode?: Mode; deliveryIntent?: string
  projectId?: string; title?: string; modelSelection?: Model; runtimeMode?: string
  interactionMode?: string; branch?: string | null; worktreePath?: string | null
}
export interface PhotoInfo { type: string; name: string; mimeType: string; sizeBytes: number; id?: string }
export interface Upload { relativeUrl: string; attachmentId: string }
interface UploadFrame { _tag: string; id: string; tag: string; payload: PhotoInfo; headers: string[][] }
export function uploadFrame(info: PhotoInfo): string {
  const f: UploadFrame = {_tag:'Request',id:'1',tag:'attachments.createUploadUrl',headers:[],payload:info}
  return JSON.stringify(f)
}
interface Frame { _tag: string; id: string; tag: string; payload: Command; headers: string[][] }
export interface Receipt { sequence?: number; relativeUrl?: string; attachmentId?: string; enabled?: boolean; servers?: McpServer[]; parentPath?: string; entries?: Folder[] }
interface Exit { _tag: string; value?: Receipt }
export interface Envelope { _tag: string; requestId?: string; exit?: Exit }

export function pairing(link: string): Pairing {
  const fields = link.trim().split('/pair#token=')
  if (fields.length !== 2 || !/^https:\/\/[a-zA-Z0-9.-]+(:[0-9]{1,5})?$/.test(fields[0])) {
    throw new Error('请粘贴完整的 HTTPS 配对链接')
  }
  const code = decodeURIComponent(fields[1].split('&')[0])
  if (!code || /\s/.test(code)) throw new Error('配对码为空或格式有误')
  return { origin: fields[0].toLowerCase(), code: code }
}

export function exchange(code: string): string {
  return 'grant_type=urn:ietf:params:oauth:grant-type:token-exchange' +
    '&subject_token_type=urn:t3:params:oauth:token-type:environment-bootstrap' +
    '&requested_token_type=urn:ietf:params:oauth:token-type:access_token' +
    '&client_label=T3%20Pocket&client_device_type=mobile&client_os=HarmonyOS&subject_token=' +
    encodeURIComponent(code)
}
export const shellPath = '/api/orchestration/shell?omitIdleSubagents=1'
export function historyPath(id: string, bounded: boolean): string {
  return '/api/orchestration/threads/' + encodeURIComponent(id) + (bounded ? '/bounded?deferWork=1' : '/transcript')
}
export function messages(h: History, id: string): Message[] {
  if (h.threadId && h.threadId !== id) throw new Error('会话不匹配')
  const rows = h.items || h.projection?.visibleTurnItems
  if (!Array.isArray(rows)) throw new Error('无法识别消息格式')
  return rows.map((r: Row) => r.item).filter((m: Message) =>
    (m.type === 'assistant_message' || m.type === 'user_message') && typeof m.text === 'string')
}
export function busy(t: Thread): boolean {
  return !!t.activeRunId || ['queued','preparing','starting','running','waiting'].includes(t.status)
}
export function label(t: Thread): string {
  if (t.pendingRuntimeRequest || t.status === 'waiting') return '待处理'
  if (t.status === 'queued') return '排队中'
  if (busy(t)) return '运行中'
  if (t.status === 'failed') return '出错'
  if (t.status === 'completed') return '已完成'
  if (t.status === 'idle') return '空闲'
  return '已停止'
}
export function rank(t: Thread): number {
  return t.pendingRuntimeRequest || t.status === 'waiting' ? 0 : (busy(t) ? 1 : 2)
}
export function visible(shell: Shell, project: string, search: string): Thread[] {
  const names = new Map<string,string>()
  shell.projects.forEach((p: Project) => { if (!p.archivedAt) names.set(p.id,p.title) })
  const word = search.trim().toLowerCase()
  return shell.threads.filter((t: Thread) => !t.deletedAt && !t.archivedAt && names.has(t.projectId) &&
    (!project || project === t.projectId) &&
    [t.title, names.get(t.projectId) || '', t.latestVisibleMessage?.text || ''].join(' ').toLowerCase().includes(word)
  ).sort((a: Thread,b: Thread) => rank(a)-rank(b) || b.updatedAt.localeCompare(a.updatedAt))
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
export function frame(c: Command): string {
  const f: Frame = {_tag:'Request',id:'1',tag:'orchestration.dispatchCommand',headers:[],payload:c}
  return JSON.stringify(f)
}
export function receipt(data: string): string {
  const r: Envelope = JSON.parse(data) as Envelope
  if (r._tag !== 'Exit' || r.requestId !== '1') return ''
  return r.exit?._tag === 'Success' && typeof r.exit.value?.sequence === 'number' ? 'ok' : 'failed'
}
