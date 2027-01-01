export interface PreviewQuery { threadId?:string }
export interface PreviewNavigation { url?:string; title?:string }
export interface ViewerTab {
  threadId:string
  tabId:string
  runtime?:string
  navStatus?:PreviewNavigation
  canGoBack?:boolean
  canGoForward?:boolean
  updatedAt:string
}
export interface BrowserSnapshot { sessions:ViewerTab[] }
export interface ViewerDeviceSession {threadId:string; hostId:string; deviceId:string; platform:string}
export interface ViewerDevice {hostId:string;id:string;name:string;version?:string}
export interface ViewerHost {id:string;label:string;kind:string}
export interface DeviceSnapshot {
  sessions:ViewerDeviceSession[]
  devices:ViewerDevice[]
  hosts:ViewerHost[]
  easHosts?:ViewerHost[]
  simlockHosts?:ViewerHost[]
  hubBasePath:string
}
export interface ViewerServer {url:string;port:number;terminal?:PreviewQuery | null}
export interface ServerSnapshot {servers:ViewerServer[]}
export interface ViewerChoice {
  key:string
  title:string
  address:string
  tabId?:string
  updatedAt?:string
  hostId?:string
  deviceId?:string
  ios?:boolean
  serveSimOnly?:boolean
  back?:boolean
  forward?:boolean
}
export interface PreviewSetting {enableDeviceSupport?:boolean;enablePreviewTunnel?:boolean}
export interface PreviewFeatures {serverBrowser?:boolean;previewTunnelSetting?:boolean}
interface PreviewEnvironment {environmentId:string;capabilities?:PreviewFeatures}
interface PreviewLimits {previewTunnel?:boolean}
interface PreviewPolicy {limits?:PreviewLimits}
export interface PreviewSettings {environment:PreviewEnvironment;settings?:PreviewSetting;managedPolicy?:PreviewPolicy}
export interface ViewerMessage {
  type:string
  id?:string
  tabId?:string
  fileName?:string
  sizeBytes?:number
  canOperate?:boolean
  controller?:string
  generation?:number
  width?:number
  height?:number
  delta?:number
  url?:string
  action?:string
  x?:number
  y?:number
  button?:string
  buttons?:number
  clickCount?:number
  modifiers?:number
  deltaX?:number
  deltaY?:number
}

export function supportsViewer(config:PreviewSettings,environmentId:string,mode:string):boolean {
  if (!environmentId || config.environment?.environmentId !== environmentId) return false
  if (mode==='browser') return config.environment.capabilities?.serverBrowser===true
  if (mode==='device') return config.settings?.enableDeviceSupport===true
  return mode==='local' && config.settings?.enablePreviewTunnel===true && config.managedPolicy?.limits?.previewTunnel!==false
}

function safeId(id:string):boolean {
  return !!id && typeof id==='string' && id.length<=256 && !/[\x00-\x1f\x7f]/.test(id)
}

export function pairedViewerOrigin(origin:string):boolean {
  return /^https:\/\/[a-z0-9.-]+(?::[1-9]\d{0,4})?$/i.test(origin)
}

export function viewerBrowserTabs(snapshot:BrowserSnapshot,thread:string):ViewerChoice[] {
  if (!Array.isArray(snapshot.sessions) || !safeId(thread)) throw new Error('无法确认页面归属')
  const pages:ViewerChoice[]=[]
  for (const tab of snapshot.sessions) {
    if (!tab || tab.threadId!==thread || tab.runtime!=='server' || !safeId(tab.tabId) || !tab.navStatus) continue
    const address=tab.navStatus.url || ''
    if (typeof address!=='string' || typeof tab.updatedAt!=='string') continue
    pages.push({key:tab.tabId,title:tab.navStatus.title?.trim() || address || '新标签页',address:address,
      tabId:tab.tabId,updatedAt:tab.updatedAt,back:tab.canGoBack===true,forward:tab.canGoForward===true})
  }
  return pages
}

export function viewerDevices(snapshot:DeviceSnapshot,thread:string):ViewerChoice[] {
  if (!Array.isArray(snapshot.sessions) || !safeId(thread) ||
      snapshot.hubBasePath.replace(/\/$/,'') !== '/api/device-hub') throw new Error('无法确认设备来源')
  const hosts=snapshot.hosts.concat(snapshot.easHosts ?? []).concat(snapshot.simlockHosts ?? [])
  const devices:ViewerChoice[]=[]
  for (const item of snapshot.sessions) {
    if (item.threadId!==thread || !safeId(item.hostId) || !safeId(item.deviceId) ||
      (item.platform!=='ios' && item.platform!=='android')) continue
    const row=snapshot.devices.find((d:ViewerDevice) => d.id===item.deviceId && d.hostId===item.hostId)
    const host=hosts.find((h:ViewerHost) => h.id===item.hostId)
    const name=row?.name || (item.platform==='ios' ? 'iOS 模拟器' : 'Android 模拟器')
    devices.push({key:JSON.stringify([item.hostId,item.deviceId]),hostId:item.hostId,deviceId:item.deviceId,
      title:name+(host?.label ? ' · '+host.label : ''),address:row?.version || item.platform,
      serveSimOnly:host?.kind==='simlock',ios:item.platform==='ios' || host?.kind==='simlock'})
  }
  return devices
}

export function selectViewer(rows:ViewerChoice[],key:string):ViewerChoice | undefined {
  let current:ViewerChoice | undefined = undefined
  for (const row of rows) {
    if (row.key===key) return row
    if (!current || (row.updatedAt || '') > (current.updatedAt || '')) current=row
  }
  return current
}

export function viewerEndpoint(origin:string,thread:string,choice:ViewerChoice,ticket:string):string {
  if (!pairedViewerOrigin(origin) || !safeId(thread) || !ticket || ticket.length>8192) throw new Error('预览连接无效')
  const auth='&wsTicket='+encodeURIComponent(ticket)
  if (choice.tabId && safeId(choice.tabId)) {
    return 'wss://'+origin.slice(8)+'/api/preview-stream/ws?threadId='+encodeURIComponent(thread)+
      '&tabId='+encodeURIComponent(choice.tabId)+'&maxWidth=1280&maxHeight=1024'+auth
  }
  if (!choice.hostId || !choice.deviceId || !safeId(choice.hostId) || !safeId(choice.deviceId)) throw new Error('设备无效')
  return origin+'/api/device-hub/vendor/'+(choice.ios?'serve-sim':'serve-emu')+'/api/screenshot?device='+
    encodeURIComponent(choice.deviceId)+'&hostId='+encodeURIComponent(choice.hostId)+auth
}

export function remoteAddress(value:string):string {
  const cleaned=value.trim()
  if (!cleaned || cleaned.length>4096 || /[^\x21-\x7e]|\\/.test(cleaned)) return ''
  const url=/^https?:\/\//i.test(cleaned) ? cleaned : 'https://'+cleaned
  const match=url.match(/^https?:\/\/([a-z0-9.-]+|\[::1\])(?::([0-9]{1,5}))?(?:[/?#]|$)/i)
  if (!match || (match[2] && (Number(match[2])<1 || Number(match[2])>65535))) return ''
  return url
}

export interface LoopbackLink { url:string; port:number; resource:string }
export function loopbackLink(input:string):LoopbackLink | undefined {
  const text=input.trim()
  if (text.length>4096 || /[^\x21-\x7e]|\\/.test(text)) return undefined
  const match=text.match(/^(?:(https?):\/\/)?(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\])(?::([1-9]\d{0,4}))?([/?][^#]*)?(#.*)?$/i)
  if (!match) return undefined
  const scheme=(match[1] || 'http').toLowerCase()
  const port=Number(match[2] || (scheme==='https'?'443':'80'))
  const path=match[3] || '/'
  if (port>65535 || path.startsWith('//') || /%(?:0a|0d|00)/i.test(path)) return undefined
  const resource=path[0]==='?' ? '/'+path : path
  return {url:scheme+'://localhost:'+port+resource+(match[4] || ''),port:port,resource:resource}
}

export function viewerServers(snapshot:ServerSnapshot,thread:string):ViewerChoice[] {
  const choices:ViewerChoice[]=[]
  for(const row of snapshot.servers) {
    if (row.terminal?.threadId && row.terminal.threadId!==thread) continue
    const link=loopbackLink(row.url)
    if (!link || link.port !== row.port || choices.some((item:ViewerChoice)=>item.key===link.url)) continue
    choices.push({key:link.url,title:'localhost:'+link.port,address:link.url})
  }
  return choices
}

export function studioTunnel(origin:string,page:LoopbackLink,choices:ViewerChoice[],ticket:string):string {
  if (!pairedViewerOrigin(origin) || !ticket || !choices.some((row:ViewerChoice) => loopbackLink(row.address)?.port===page.port)) {
    throw new Error('请选择当前 Studio 已报告的服务端口')
  }
  return 'wss://'+origin.slice(8)+'/api/preview/tunnel?port='+page.port+'&wsTicket='+encodeURIComponent(ticket)
}

export function readPreviewPage(page:LoopbackLink):string {
  return 'GET '+page.resource+' HTTP/1.1\r\nHost: localhost:'+page.port+
    '\r\nAccept: text/html,text/plain\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n'
}

export function previewBody(text:string):string {
  if (text.length>1024*1024) throw new Error('本地页面超过预览范围')
  const end=text.indexOf('\r\n\r\n')
  if (end<0 || end>16384) throw new Error('本地页面未返回有效响应')
  const headers=text.slice(0,end)
  if (!/^HTTP\/1\.[01] 200 /.test(headers)) throw new Error('本地服务拒绝请求或尝试跳转')
  if (!/\r\ncontent-type:\s*(text\/html|text\/plain|application\/xhtml\+xml)(?:;[^\r\n]*)?(?:\r\n|$)/i.test(headers)) {
    throw new Error('仅支持本地网页或文本正文')
  }
  if (/\r\ncontent-encoding:\s*(?!identity)[^ \r\n]/i.test(headers)) throw new Error('服务返回了压缩页面')
  const raw=text.slice(end+4)
  const size=headers.match(/\r\ncontent-length:\s*(\d+)/i)?.[1]
  if (size && Number(size)!==raw.length) throw new Error('正文尚未传输完成')
  if (!/\r\ntransfer-encoding:\s*chunked\s*(?:\r\n|$)/i.test(headers)) return raw
  let cursor=0
  let result=''
  while (cursor<raw.length) {
    const next=raw.indexOf('\r\n',cursor)
    if (next<cursor || next-cursor>64) break
    const size=raw.slice(cursor,next).split(';')[0]
    if (!/^[0-9a-f]+$/i.test(size)) break
    const n=parseInt(size,16)
    if (n===0) return result
    cursor=next+2
    if (cursor+n+2>raw.length || raw.slice(cursor+n,cursor+n+2)!=='\r\n') break
    result+=raw.slice(cursor,cursor+n)
    cursor+=n+2
  }
  throw new Error('本地页面内容不完整')
}

export interface PreviewDownload { id:string; fileName:string; sizeBytes:number }
export function previewDownloadNotice(raw:string):PreviewDownload | undefined {
  if (!raw || raw.length>16384 || !raw.includes('download')) return undefined
  try {
    const msg=JSON.parse(raw) as ViewerMessage
    if (msg.type!=='download' || !msg.id || !safeId(msg.id) || typeof msg.fileName!=='string' ||
      typeof msg.sizeBytes!=='number' || !Number.isSafeInteger(msg.sizeBytes) || msg.sizeBytes<0 || msg.sizeBytes>1073741824) return undefined
    const name=msg.fileName.replace(/[\x00-\x1f\x7f\\\/:\u202a-\u202e\u2066-\u2069]/g,'_').trim().replace(/^\.+/,'').slice(0,160)
    return {id:msg.id,fileName:name || 'download',sizeBytes:msg.sizeBytes}
  } catch (_) { return undefined }
}

export function previewDownloadPath(thread:string,tab:string,id:string):string {
  if (!safeId(thread) || !safeId(tab) || !safeId(id)) throw new Error('下载标识无效')
  return '/api/preview-stream/download?threadId='+encodeURIComponent(thread)+'&tabId='+encodeURIComponent(tab)+'&id='+encodeURIComponent(id)
}

export function viewerControl(raw:string):ViewerMessage | undefined {
  if (!raw || raw.length>65536) return undefined
  try {
    const row=JSON.parse(raw) as ViewerMessage
    if (row?.type==='popup' && row.tabId && safeId(row.tabId)) return row
    if (row?.type==='control' && typeof row.canOperate==='boolean' && Number.isInteger(row.generation) &&
       ['you','agent','another-viewer','unclaimed'].includes(row.controller || '')) return row
    if (row?.type==='viewport' && Number.isInteger(row.width) && Number.isInteger(row.height) &&
       (row.width || 0)>0 && (row.height || 0)>0 && (row.width || 0)<=16384 && (row.height || 0)<=16384) return row
  } catch (_) {}
  return undefined
}

export function viewerPointer(x:number,y:number,w:number,h:number,viewportW:number,viewportH:number):ViewerMessage[] {
  if (![x,y,w,h,viewportW,viewportH].every((v:number)=>Number.isFinite(v)) || Math.min(w,h,viewportW,viewportH)<=0) return []
  const scale=Math.min(w/viewportW,h/viewportH)
  const pageX=Math.floor((x-(w-viewportW*scale)/2)/scale)
  const pageY=Math.floor((y-(h-viewportH*scale)/2)/scale)
  if (pageX<0 || pageY<0 || pageX>=viewportW || pageY>=viewportH) return []
  return ['down','up'].map((action:string):ViewerMessage=>({type:'mouse',action:action,button:'left',
    buttons:action==='down'?1:0,clickCount:1,modifiers:0,x:pageX,y:pageY}))
}
