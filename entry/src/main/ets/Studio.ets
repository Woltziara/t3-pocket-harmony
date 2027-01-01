import { FULL_THREAD_FILE_BYTES, validFullTextLength } from './FilePreview'
import { readablePath } from './FileTree'
import { readFailure, readFailureText } from './Wire'
import { http, webSocket } from '@kit.NetworkKit'
import { asset } from '@kit.AssetStoreKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { acceptSnapshot } from './Recovery'
import { Envelope, PhotoInfo, Receipt, uploadFrame, Command, Environment, Grant, History, TimelineEntry, Pairing, Project, ProjectCreate, McpGateway, mcpGatewayFrame, FolderListing, browseFrame, QueuedRun, queuedRuns, RuntimeRequest, SecretResponse, Session, Shell, exchange, frame, historyPath, timeline, localUserMessages, receipt, fullShellPath, shellPath, rpcFrame, streamControl, WorkflowDetail, verifiedEnvironment, allowsProviderSwitch, allowsLivePermissions, steerableRun, ThreadFork } from './Wire'

function alias(key: string = ''): asset.AssetMap {
  const a: asset.AssetMap = new Map()
  a.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(key ? 'T3Pocket/studio/' + key : 'T3Pocket/v1'))
  return a
}
async function storeSession(session: Session, key: string = ''): Promise<void> {
  const a = alias(key)
  a.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(JSON.stringify(session)))
  a.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED)
  a.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE)
  try { await asset.add(a) } catch (e) { throw new Error('无法保存设备配对') }
}
export async function remember(session: Session): Promise<void> {
  if (session.workspaceKey) await storeSession(session,session.workspaceKey)
  await storeSession(session)
}
export async function restore(key: string = ''): Promise<Session | undefined> {
  const a = alias(key)
  a.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL)
  try {
    const found = await asset.query(a)
    if (!found.length) return undefined
    const data = found[0].get(asset.Tag.SECRET) as Uint8Array
    return JSON.parse(util.TextDecoder.create('utf-8').decodeToString(data)) as Session
  } catch (e) {
    if ((e as BusinessError).code === asset.ErrorCode.NOT_FOUND) return undefined
    throw new Error('请先解锁手机，再读取已保存的连接')
  }
}
async function removeSession(key: string = ''): Promise<void> {
  try { await asset.remove(alias(key)) } catch(e) {
    if ((e as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('设备未能清除配对，请重试')
  }
}
export async function forget(key: string = ''): Promise<void> {
  if (key) await removeSession(key)
  await removeSession()
}

interface Headers {
  'Content-Type': string
  'x-t3-orchestration-protocol': string
  Authorization?: string
}
interface Ticket { ticket: string }
export interface Feed {
  canSwitchProvider: boolean; canSwitchPermissions: boolean; steerableRunId: string
  lines: TimelineEntry[]; localUserMessageIds: string[]; limited: boolean; eventLogId?: string; snapshotSequence?: number
  runtimeRequests: RuntimeRequest[]
  queued: QueuedRun[]
}
export class CommandRejected extends Error {}

async function request(s: Session, path: string, post: boolean = false, body: string = '', contentType: string = ''): Promise<string> {
  const conn = http.createHttp()
  const headers: Headers = {
    'Content-Type': contentType || (body ? 'application/x-www-form-urlencoded' : 'application/json'),
    'x-t3-orchestration-protocol': '2'
  }
  if (s.token) headers.Authorization = 'Bearer ' + s.token
  const opts: http.HttpRequestOptions = {
    method: post ? http.RequestMethod.POST : http.RequestMethod.GET,
    header: headers, usingCache: false, maxRedirects: 0, connectTimeout: 8000,
    readTimeout: 18000, maxLimit: 16*1024*1024, expectDataType: http.HttpDataType.STRING
  }
  if (body) opts.extraData = body
  let res: http.HttpResponse
  try { res = await conn.request(s.origin + path, opts) }
  catch (e) {
    throw new Error(contentType ? '添加结果未确认，请先刷新项目列表' : '网络连接失败，请检查 Studio 或 cpolar')
  }
  finally { conn.destroy() }
  if (contentType && res.responseCode === 403) throw new Error('当前连接没有添加项目的权限')
  if (res.responseCode === 401 || res.responseCode === 403) throw new Error('请重新配对或检查权限')
  if (contentType && res.responseCode >= 400 && res.responseCode < 500) {
    throw new Error('Studio 未接受项目。请确认目录已存在且还没有添加到 T3 Code')
  }
  if (contentType && res.responseCode >= 500) throw new Error('添加结果未确认，请先刷新项目列表')
  if (res.responseCode >= 400 && body) throw new Error('配对码无效或过期，请重新扫码')
  if (res.responseCode !== 200) throw new Error('Studio 暂不可用（' + res.responseCode + '）')
  const text = res.result as string
  if (!text.trim().startsWith('{')) throw new Error('此地址没有返回 T3 数据')
  return text
}
export async function describe(s: Session): Promise<Environment> {
  const raw = await request({origin:s.origin,token:''},'/.well-known/t3/environment')
  return verifiedEnvironment(JSON.parse(raw) as Environment,s.environmentId)
}
export async function login(p: Pairing): Promise<Session> {
  const target: Session = {origin:p.origin,token:''}
  const environment = await describe(target)
  const grant = JSON.parse(await request(target,'/oauth/token',true,exchange(p.code))) as Grant
  if (grant.token_type !== 'Bearer' || !grant.access_token) throw new Error('此服务器不支持当前配对方式')
  return {origin:p.origin,token:grant.access_token,workspaceKey:util.generateRandomUUID(),environmentId:environment.environmentId}
}
async function readShell(s: Session, path: string): Promise<Shell> {
  const data = JSON.parse(await request(s,path)) as Shell
  if (!Array.isArray(data.threads) || !Array.isArray(data.projects)) throw new Error('请检查 T3 Code 版本')
  return data
}

export async function fetchShell(s: Session, selectedId: string = ''): Promise<Shell> {
  const listed = await readShell(s,shellPath)
  if (!selectedId || listed.threads.some(row => row.id === selectedId)) return listed

  // Studio omits idle subagents from the sidebar, including a child that just finished.
  const full = await readShell(s,fullShellPath)
  if (!acceptSnapshot(listed,full) || listed.eventLogId !== full.eventLogId) {
    throw new Error('Studio 会话列表正在更新，请稍后重试')
  }
  const visible = new Set(listed.threads.map(row => row.id))
  full.threads = full.threads.filter(row => row.id === selectedId || visible.has(row.id))
  return full
}
export async function fetchFeed(s: Session,id: string,full: boolean): Promise<Feed> {
  const h = JSON.parse(await request(s,historyPath(id,true))) as History
  const recent = timeline(h,id)
  let lines = recent
  if (full && h.hasMoreHistory) {
    const older = JSON.parse(await request(s,historyPath(id,false))) as History
    const localIds = new Set(recent.map((line: TimelineEntry) => line.key))
    const all = timeline(older,id)
    const boundary = all.findIndex((line: TimelineEntry) => localIds.has(line.key))
    if (recent.length && boundary < 0) throw new Error('历史记录尚未对齐，请重新加载')
    lines = all.slice(0,Math.max(boundary,0)).concat(recent)
  }
  return {steerableRunId:steerableRun(h,id),canSwitchPermissions:allowsLivePermissions(h,id),canSwitchProvider:allowsProviderSwitch(h,id),lines:lines,localUserMessageIds:localUserMessages(h,id,lines),limited:!full && !!h.hasMoreHistory,
    runtimeRequests:h.projection?.thread?.id === id ? (h.projection.runtimeRequests ?? []) : [],
    queued:queuedRuns(h,id),
    eventLogId:h.eventLogId,snapshotSequence:h.snapshotSequence}
}

export async function previewTicket(s:Session):Promise<string> {
  const result=JSON.parse(await request(s,'/api/auth/websocket-ticket/media',true)) as Ticket
  if (!result.ticket) throw new Error('无法取得预览权限')
  return result.ticket
}

async function socketAddress(s: Session): Promise<string> {
  const t = JSON.parse(await request(s,'/api/auth/websocket-ticket',true)) as Ticket
  if (!t.ticket) throw new Error('无法取得指令通道')
  return 'wss://' + s.origin.slice(8) + '/ws?orchestrationProtocol=2&wsTicket=' + encodeURIComponent(t.ticket)
}

function decodeEnvelope(data: string | ArrayBuffer): Envelope {
  const raw = typeof data === 'string' ? data : util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(data))
  return JSON.parse(raw) as Envelope
}

export function subscribe(s: Session, method: string, payload: Object,
  receive: (value: Object) => void, disconnected: () => void): () => void {
  const ws = webSocket.createWebSocket()
  let closed = false
  let opened = false
  const end = (cancel: boolean): void => {
    if (closed) return
    closed = true
    clearTimeout(timeout)
    if (cancel && opened) {
      ws.send(streamControl('Interrupt')).catch(() => false).finally(() => { ws.close().catch(() => {}) })
    } else ws.close().catch(() => {})
    if (!cancel) disconnected()
  }
  const timeout = setTimeout(() => end(false),16000)
  ws.on('open', () => {
    if (closed || opened) return
    opened = true
    ws.send(rpcFrame(method,payload)).then((ok: boolean) => { if (!ok) end(false) }).catch(() => end(false))
  })
  ws.on('message', (error: BusinessError, data: string | ArrayBuffer) => {
    if (closed) return
    if (error) { end(false); return }
    try {
      const frame = decodeEnvelope(data)
      if (frame.requestId !== '1') return
      if (frame._tag === 'Exit') { end(false); return }
      if (frame._tag !== 'Chunk' || !Array.isArray(frame.values)) return
      clearTimeout(timeout)
      ws.send(streamControl('Ack')).catch(() => end(false))
      frame.values.forEach((value: Object) => { if (!closed) receive(value) })
    } catch (e) { end(false) }
  })
  ws.on('close', () => end(false))
  ws.on('error', () => end(false))
  socketAddress(s).then((url: string) => {
    if (!closed) ws.connect(url).then((ok: boolean) => { if (!ok) end(false) }).catch(() => end(false))
  }).catch(() => end(false))
  return () => end(true)
}

// An ambiguous disconnect must never retry a write.
async function rpc(s: Session, body: string, operation: string, current?: () => boolean): Promise<Receipt> {
  const url = await socketAddress(s)
  const ws = webSocket.createWebSocket()
  return new Promise<Receipt>((resolve,reject) => {
    let done = false
    let sent = false
    let timer = -1
    const finish = (status: string,result?: Receipt): void => {
      if (done) return
      done = true
      clearTimeout(timer)
      ws.close().catch(() => {})
      if (status === 'ok' && result) resolve(result)
      else if (operation === 'read') {
        reject(new Error('读取失败：' + readFailureText(status)))
      }
      else if (operation === 'browse') {
        reject(new Error(status === 'failed' ? 'Studio 没有返回目录。请检查此连接的目录权限，或换一个位置' : '暂时无法读取目录，请重试'))
      }
      else if (operation === 'mcp') reject(new Error('当前连接无法读取 Studio 的 MCP 网关状态'))
      else if (status === 'rejected') reject(new CommandRejected('Studio 拒绝了操作，请刷新后检查会话状态'))
      else reject(new Error(sent ? '未收到回执，请先查看会话再决定是否重发' : '未能建立指令通道，请重试'))
    }
    timer = setTimeout(() => finish('timeout'),operation === 'read' ? 45000 : 16000)
    ws.on('open', () => {
      if (done || sent) return
      if (current && !current()) { finish('rejected'); return }
      sent = true
      ws.send(body).then((ok: boolean) => { if (!ok) finish('send') }).catch(() => finish('send'))
    })
    ws.on('message', (err: BusinessError, data: string | ArrayBuffer) => {
      if (done || !sent) return
      if (err) { finish('error'); return }
      try {
        const reply = decodeEnvelope(data)
        if (reply.requestId !== '1' || reply._tag !== 'Exit') return
        const value = reply.exit?.value
        if (operation === 'upload') {
          finish(reply.exit?._tag === 'Success' && value?.attachmentId ? 'ok' : 'failed', value)
        } else if (operation === 'browse') {
          finish(reply.exit?._tag === 'Success' && typeof value?.parentPath === 'string' &&
            Array.isArray(value.entries) ? 'ok' : 'failed', value)
        } else if (operation === 'mcp') {
          finish(reply.exit?._tag === 'Success' && typeof value?.enabled === 'boolean' &&
            Array.isArray(value.servers) ? 'ok' : 'failed', value)
        } else if (operation === 'workflow' || operation === 'read') {
          finish(reply.exit?._tag === 'Success' ? 'ok' : operation === 'read' ? readFailure(reply) : 'rejected', value ?? {})
        } else {
          const outcome = reply.exit?._tag === 'Failure' ? 'rejected' :
            receipt(JSON.stringify(reply)) === 'ok' ? 'ok' : 'protocol'
          finish(outcome, value)
        }
      } catch (e) { finish('protocol') }
    })
    ws.on('close', () => finish('closed'))
    ws.on('error', () => finish('error'))
    ws.connect(url).then((ok: boolean) => { if (!ok) finish('connect') }).catch(() => finish('connect'))
  })
}

export async function dispatch(s: Session,c: Command | ThreadFork): Promise<void> {
  await rpc(s,frame(c),'dispatch')
}
export async function workflowDetail(s: Session,runId: string): Promise<WorkflowDetail> {
  const result = await rpc(s,rpcFrame('workflows.get',{ runId:runId }),'workflow') as Object as WorkflowDetail
  if (result.run?.runId !== runId || !Array.isArray(result.steps)) throw new Error('工作流记录不匹配')
  return result
}
export async function workflowOperation(s: Session,method: string,payload: Object): Promise<void> {
  await rpc(s,rpcFrame(method,payload),'workflow')
}
interface SessionAccess { authenticated: boolean; permissions?: string[]; scopes?: string[] }
export async function settingsSpeechModels(s:Session):Promise<Object> {
  await describe(s)
  return JSON.parse(await request(s,'/api/voice/models')) as Object
}

export async function sessionPermissions(s: Session): Promise<string[]> {
  await describe(s)
  const state = JSON.parse(await request(s,'/api/auth/session')) as SessionAccess
  const granted = state.permissions ?? state.scopes
  if (!state.authenticated || !Array.isArray(granted)) throw new Error('无法确认当前配对权限')
  return granted
}

export async function terminalAccess(s: Session): Promise<boolean> {
  return (await sessionPermissions(s)).includes('terminal:operate')
}

export async function terminalWrite(s: Session,threadId: string,terminalId: string,data: string,pid: number): Promise<void> {
  if (!data || data.length > 65536) throw new Error('终端输入长度超出限制')
  const payload: TerminalInput = {threadId,terminalId,data,expectedPid:pid}
  await rpc(s,rpcFrame('terminal.write',payload),'workflow')
}

interface TerminalInput { threadId: string; terminalId: string; data: string; expectedPid: number }

export async function taskWrite(s: Session,method: string,payload: Object): Promise<Object> {
  await describe(s)
  return await rpc(s,rpcFrame(method,payload),'workflow')
}

export async function studioPrDiff(s: Session, payload: Object): Promise<Object> {
  await describe(s)
  return JSON.parse(await request(s,'/api/pull-requests/diff',true,JSON.stringify(payload),'application/json')) as Object
}

export async function studioMcp(s:Session,method:string,payload:Object,current:()=>boolean):Promise<Object> {
  return await rpc(s,rpcFrame(method,payload),'workflow',current)
}

export async function studioRead(s: Session,method: string,payload: Object): Promise<Object> {
  try { await describe(s) } catch (e) { throw new Error('读取失败：无法确认已配对的 Studio') }
  return await rpc(s,rpcFrame(method,payload),'read')
}
interface AttachmentResource { _tag: string; attachmentId: string; fileName: string; mimeType: string }
interface WorkspaceAsset { _tag: string; cwd: string; path: string }
interface ThreadAsset { _tag: string; threadId: string; path: string; disposition?:string }
interface AssetRequest { resource: AttachmentResource | WorkspaceAsset | ThreadAsset }

export async function workspaceAsset(s: Session, root: string, path: string, threadId: string = ''): Promise<string> {
  if (!root || !path || !readablePath(path)) throw new Error('媒体路径无效')
  const resource: WorkspaceAsset | ThreadAsset = threadId ?
    {_tag:'media-file',threadId:threadId,path:path} as ThreadAsset :
    {_tag:'draft-workspace-file',cwd:root,path:path} as WorkspaceAsset
  const request: AssetRequest = {resource:resource}
  return await resolveAsset(s,request)
}

interface ToolDocument { _tag:string; attachmentId:string; fileName:string; mimeType:string; disposition:string
  renderIntent:string; mcpAppDocumentId:string }
interface ToolDocumentRequest { resource:ToolDocument }
interface ToolDocumentGrant extends AssetLink { mcpAppDocumentProof?:string }

export async function toolDocument(s:Session,assetId:string,tool:string,documentId:string):Promise<string[]> {
  const resource:ToolDocument = {_tag:'attachment',attachmentId:assetId,
    fileName:(tool.replace(/[^a-zA-Z0-9_.-]+/g,'-').slice(0,80)||'app')+'.html',
    mimeType:'text/html',disposition:'inline',renderIntent:'mcp-app',mcpAppDocumentId:documentId}
  const payload:ToolDocumentRequest={resource:resource}
  const grant=await studioRead(s,'assets.createUrl',payload) as ToolDocumentGrant
  const proof=grant.mcpAppDocumentProof
  if (!proof || typeof proof !== 'string' || proof.length>8192 || !proof.trim()) throw new Error('Studio 尚不支持独立的工具页面')
  const url=validatedAsset(s,grant)
  const conn=http.createHttp()
  const cap=4*1024*1024
  try {
    const response=await conn.request(url,{
      method:http.RequestMethod.GET,maxRedirects:0,usingCache:false,connectTimeout:6000,readTimeout:15000,
      maxLimit:cap,expectDataType:http.HttpDataType.STRING
    })
    if (response.responseCode!==200 || typeof response.result!=='string' || !response.result ||
        response.result.length>cap || !response.result.includes('postMessage')) {
      throw new Error('工具页面未附带可验证的文档通道')
    }
    return [response.result,proof]
  } finally { conn.destroy() }
}

async function resolveAsset(s: Session, request: AssetRequest): Promise<string> {
  const link = await studioRead(s,'assets.createUrl',request) as AssetLink
  return validatedAsset(s,link)
}

function validatedAsset(s:Session,link:AssetLink):string {
  if (typeof link.relativeUrl !== 'string' || link.relativeUrl.length > 16384 || !/^\/api\/assets\/(?!\.{1,2}\/)[\w.-]+\/(?!(?:\.|%2[eE]){1,2}$)[^/\\?#\s]+$/.test(link.relativeUrl)) {
    throw new Error('Studio 返回的资源地址无效')
  }
  return s.origin + link.relativeUrl
}
interface AssetLink { relativeUrl: string }
export async function fullThreadText(s:Session,threadId:string,root:string,path:string):Promise<string> {
  if (!threadId || !root || !readablePath(path)) throw new Error('文件不属于当前会话')
  const resource:ThreadAsset={_tag:'media-file',threadId:threadId,path:root.replace(/\/+$/,'')+'/'+path,disposition:'attachment'}
  const request:AssetRequest={resource:resource}
  const url=await resolveAsset(s,request)
  const connection=http.createHttp()
  try {
    const response=await connection.request(url,{method:http.RequestMethod.GET,maxRedirects:0,usingCache:false,
      connectTimeout:8000,readTimeout:40000,maxLimit:FULL_THREAD_FILE_BYTES,expectDataType:http.HttpDataType.ARRAY_BUFFER})
    const headers=response.header as Record<string,string>
    const length=String(headers['content-length'] ?? headers['Content-Length'] ?? '')
    if (response.responseCode!==200 || !(response.result instanceof ArrayBuffer) ||
        !validFullTextLength(length,response.result.byteLength)) throw new Error('无法确认文件大小')
    return util.TextDecoder.create('utf-8',{fatal:true}).decodeToString(new Uint8Array(response.result))
  } finally { connection.destroy() }
}

export async function downloadWorkspaceFile(s:Session,root:string,path:string,threadId:string=''):Promise<ArrayBuffer> {
  const url = await workspaceAsset(s,root,path,threadId)
  const conn = http.createHttp()
  const limit = 20*1024*1024
  try {
    const response = await conn.request(url,{
      method:http.RequestMethod.GET, maxRedirects:0, usingCache:false, connectTimeout:8000, readTimeout:40000,
      maxLimit:limit, expectDataType:http.HttpDataType.ARRAY_BUFFER
    })
    if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer) ||
        response.result.byteLength > limit) throw new Error('文件预览读取失败或超过 20 MB')
    return response.result
  } finally { conn.destroy() }
}

export async function downloadAttachment(s: Session,info: PhotoInfo): Promise<ArrayBuffer> {
  if (!info.id || !/^[a-zA-Z0-9_-]{1,128}$/.test(info.id) || !Number.isSafeInteger(info.sizeBytes) ||
      info.sizeBytes < 1 || info.sizeBytes > 50*1024*1024 || !['image','file'].includes(info.type)) {
    throw new Error('此附件无法在手机保存')
  }
  const payload: AssetRequest = {resource:{_tag:'attachment',attachmentId:info.id,fileName:info.name,mimeType:info.mimeType}}
  const address = await resolveAsset(s,payload)
  const conn = http.createHttp()
  try {
    const response = await conn.request(address,{
      method:http.RequestMethod.GET, maxRedirects:0, usingCache:false, connectTimeout:8000, readTimeout:40000,
      maxLimit:50*1024*1024, expectDataType:http.HttpDataType.ARRAY_BUFFER
    })
    if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer) ||
        response.result.byteLength !== info.sizeBytes) throw new Error('附件未完整读取')
    return response.result
  } finally { conn.destroy() }
}
interface StoreSecret { threadId: string; value: string }
interface SecretFile { file: string }
export async function storePastedSecret(s: Session,threadId: string,value: string): Promise<string> {
  const payload: StoreSecret = {threadId:threadId,value:value}
  const result = await rpc(s,rpcFrame('secrets.storePasted',payload),'workflow') as Object as SecretFile
  return result.file || ''
}
export async function answerSecret(s: Session,payload: SecretResponse): Promise<void> {
  await rpc(s,rpcFrame('secrets.answerRequest',payload),'workflow')
}
export async function uploadPhoto(s: Session,info: PhotoInfo,data: ArrayBuffer): Promise<PhotoInfo> {
  const grant = await rpc(s,uploadFrame(info),'upload')
  const path = grant.relativeUrl
  if (!grant.attachmentId || !path || !/^\/api\/attachments\/upload\/(?!\.{1,2}$)[a-zA-Z0-9_.-]+$/.test(path)) {
    throw new Error('无法取得附件上传地址')
  }
  const conn = http.createHttp()
  try {
    const response = await conn.request(s.origin+path,{
      method:http.RequestMethod.POST,extraData:data,maxRedirects:0,usingCache:false,connectTimeout:9000,
      readTimeout:45000,header:{'Content-Type':info.mimeType}
    })
    if (response.responseCode !== 204) throw new Error('上传未完成')
  } catch(e) { throw new Error('附件上传失败，指令未发送') }
  finally { conn.destroy() }
  return {id:grant.attachmentId,type:info.type,name:info.name,mimeType:info.mimeType,sizeBytes:info.sizeBytes}
}

export async function addProject(s: Session, command: ProjectCreate): Promise<Project> {
  const raw = await request(s, '/api/projects/mutate', true, JSON.stringify(command), 'application/json')
  const project = JSON.parse(raw) as Project
  if (project.id !== command.projectId) throw new Error('添加结果未确认，请先刷新项目列表')
  return project
}

export async function fetchMcp(s: Session): Promise<McpGateway> {
  const result = await rpc(s, mcpGatewayFrame(), 'mcp')
  return { enabled: result.enabled === true, servers: result.servers || [] }
}

export async function fetchFolders(s: Session, path: string): Promise<FolderListing> {
  const result = await rpc(s, browseFrame(path), 'browse')
  return { parentPath: result.parentPath || path, entries: result.entries || [] }
}

interface DevicePairInput { label?: string; scopes: string[] }
interface PairingOutput { id: string; expiresAt: string; credential: string; purpose?: string; access?: string }
interface RevokeInput { id:string }
interface RevokedPairing { revoked: boolean }

export async function issueDevicePairing(s: Session,scopes: string[],label: string): Promise<PairingOutput> {
  const payload: DevicePairInput = {scopes:scopes}
  if (label) payload.label = label
  const raw = await request(s,'/api/auth/pairing-token',true,JSON.stringify(payload),'application/json')
  return JSON.parse(raw) as PairingOutput
}

export async function revokeDevicePairing(s: Session,id: string): Promise<boolean> {
  const input: RevokeInput = {id:id}
  const raw = await request(s,'/api/auth/pairing-links/revoke',true,JSON.stringify(input),'application/json')
  return (JSON.parse(raw) as RevokedPairing).revoked === true
}

interface PeerCodeRequest { label: string; access: string; purpose: string }

export async function issuePeerApproval(s: Session,access: string): Promise<PairingOutput> {
  const input: PeerCodeRequest = {label:'Studio peer',access:access,purpose:'peer-link'}
  const raw = await request(s,'/api/auth/pairing-token',true,JSON.stringify(input),'application/json')
  const result = JSON.parse(raw) as PairingOutput
  if (result.purpose !== 'peer-link' || result.access !== access || !result.id || !result.credential ||
    !(Date.parse(result.expiresAt) > Date.now())) throw new Error('peer-unsupported')
  return result
}

// Deleting a saved alternate endpoint must never remove the current Studio.
export async function removeIdleStudio(key:string,active:string): Promise<void> {
  if (!/^[0-9a-f-]{36}$/.test(key) || !active || key === active) throw new Error('active-studio')
  const current = await restore()
  if (current?.workspaceKey !== active) throw new Error('changed-studio')
  await removeSession(key)
}
