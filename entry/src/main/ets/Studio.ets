import { http, webSocket } from '@kit.NetworkKit'
import { asset } from '@kit.AssetStoreKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { Envelope, PhotoInfo, Receipt, uploadFrame, Command, Grant, History, Message, Pairing, Project, ProjectCreate, McpGateway, mcpGatewayFrame, FolderListing, browseFrame, Session, Shell, exchange, frame, historyPath, messages, receipt, shellPath } from './Wire'

function alias(): asset.AssetMap {
  const a: asset.AssetMap = new Map()
  a.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('T3Pocket/v1'))
  return a
}
export async function remember(session: Session): Promise<void> {
  const a = alias()
  a.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(JSON.stringify(session)))
  a.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED)
  a.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE)
  try { await asset.add(a) } catch (e) { throw new Error('无法保存设备配对') }
}
export async function restore(): Promise<Session | undefined> {
  const a = alias()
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
export async function forget(): Promise<void> {
  try { await asset.remove(alias()) } catch(e) {
    if ((e as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('设备未能清除配对，请重试')
  }
}

interface Headers {
  'Content-Type': string
  'x-t3-orchestration-protocol': string
  Authorization?: string
}
interface Ticket { ticket: string }
export interface Feed { lines: Message[]; limited: boolean }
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
export async function login(p: Pairing): Promise<Session> {
  const grant = JSON.parse(await request({origin:p.origin,token:''},'/oauth/token',true,exchange(p.code))) as Grant
  if (grant.token_type !== 'Bearer' || !grant.access_token) throw new Error('此服务器不支持当前配对方式')
  return {origin:p.origin,token:grant.access_token}
}
export async function fetchShell(s: Session): Promise<Shell> {
  const data = JSON.parse(await request(s,shellPath)) as Shell
  if (!Array.isArray(data.threads) || !Array.isArray(data.projects)) throw new Error('请检查 T3 Code 版本')
  return data
}
export async function fetchFeed(s: Session,id: string,full: boolean): Promise<Feed> {
  const h = JSON.parse(await request(s,historyPath(id,!full))) as History
  return {lines:messages(h,id),limited:!full && !!h.hasMoreHistory}
}

// One command per socket. An ambiguous disconnect must never retry a write.
async function rpc(s: Session, body: string, operation: string): Promise<Receipt> {
  const t = JSON.parse(await request(s,'/api/auth/websocket-ticket',true)) as Ticket
  if (!t.ticket) throw new Error('无法取得指令通道')
  const ws = webSocket.createWebSocket()
  const url = 'wss://' + s.origin.slice(8) + '/ws?orchestrationProtocol=2&wsTicket=' + encodeURIComponent(t.ticket)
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
      else if (operation === 'browse') {
        reject(new Error(status === 'failed' ? 'Studio 没有返回目录。请检查此连接的目录权限，或换一个位置' : '暂时无法读取目录，请重试'))
      }
      else if (operation === 'mcp') reject(new Error('当前连接无法读取 Studio 的 MCP 网关状态'))
      else if (status === 'failed') reject(new Error('Studio 拒绝了操作，请刷新后检查会话状态'))
      else reject(new Error(sent ? '未收到回执，请先查看会话再决定是否重发' : '未能建立指令通道，请重试'))
    }
    timer = setTimeout(() => finish('timeout'),16000)
    ws.on('open', () => {
      if (done || sent) return
      sent = true
      ws.send(body).then((ok: boolean) => { if (!ok) finish('send') }).catch(() => finish('send'))
    })
    ws.on('message', (err: BusinessError, data: string | ArrayBuffer) => {
      try {
        const raw = typeof data === 'string' ? data : util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(data))
        const reply = JSON.parse(raw) as Envelope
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
        } else {
          finish(receipt(raw), value)
        }
      } catch (e) { finish('protocol') }
    })
    ws.on('close', () => finish('closed'))
    ws.on('error', () => finish('error'))
    ws.connect(url).then((ok: boolean) => { if (!ok) finish('connect') }).catch(() => finish('connect'))
  })
}

export async function dispatch(s: Session,c: Command): Promise<void> {
  await rpc(s,frame(c),'dispatch')
}
export async function uploadPhoto(s: Session,info: PhotoInfo,data: ArrayBuffer): Promise<PhotoInfo> {
  const grant = await rpc(s,uploadFrame(info),'upload')
  const path = grant.relativeUrl
  if (!grant.attachmentId || !path || !/^\/api\/attachments\/upload\/[a-zA-Z0-9_-]+[.][a-zA-Z0-9_-]+$/.test(path)) {
    throw new Error('无法取得截图上传地址')
  }
  const conn = http.createHttp()
  try {
    const response = await conn.request(s.origin+path,{
      method:http.RequestMethod.POST,extraData:data,maxRedirects:0,usingCache:false,connectTimeout:9000,
      readTimeout:45000,header:{'Content-Type':info.mimeType}
    })
    if (response.responseCode !== 204) throw new Error('上传未完成')
  } catch(e) { throw new Error('图片上传失败，指令未发送') }
  finally { conn.destroy() }
  return {id:grant.attachmentId,type:'image',name:info.name,mimeType:info.mimeType,sizeBytes:info.sizeBytes}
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
