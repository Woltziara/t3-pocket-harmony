import { http, webSocket } from '@kit.NetworkKit'
import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { previewTicket } from '../Studio'
import { Session } from '../Wire'
import { ViewerChoice, LoopbackLink, ViewerMessage, viewerEndpoint, studioTunnel, readPreviewPage, previewBody,
  pairedViewerOrigin } from './PreviewProtocol'
import { staticDocument, BookBlock } from '../BookPreview'

const maxFrame=8*1024*1024
async function readFrame(buffer:ArrayBuffer):Promise<image.PixelMap> {
  if (!buffer.byteLength || buffer.byteLength>maxFrame) throw new Error('画面长度异常')
  const source=image.createImageSource(buffer)
  try {
    const info=await source.getImageInfo()
    const width=info.size.width
    const height=info.size.height
    if (!width || !height || width*height>20000000) throw new Error('画面尺寸异常')
    const scale=Math.min(1,1920/Math.max(width,height))
    return await source.createPixelMap({desiredSize:{width:Math.max(1,Math.round(width*scale)),height:Math.max(1,Math.round(height*scale))}})
  } finally { await source.release() }
}

// Tunnel responses are byte-framed, including HTTP chunk sizes. Convert only after deframing.
function byteString(bytes:ArrayBuffer):string {
  let value=''
  const data=new Uint8Array(bytes)
  for (let i=0;i<data.length;i++) value+=String.fromCharCode(data[i])
  return value
}
function htmlBytes(raw:string):Uint8Array {
  const bytes=new Uint8Array(raw.length)
  for(let i=0;i<raw.length;i++) bytes[i]=raw.charCodeAt(i)
  return bytes
}

export interface ViewerEvents {
  frame:(picture:image.PixelMap) => void
  text:(value:string) => void
  content:(data:BookBlock[]) => void
  failed:(message:string) => void
}

export class PreviewTransport {
  private socket?:webSocket.WebSocket = undefined
  private httpRequest?:http.HttpRequest = undefined
  private timer:number = -1
  private deadline:number = -1
  private stopped:boolean = false
  private decoding:boolean = false
  private nextFrame?:ArrayBuffer = undefined
  private events:ViewerEvents
  private session:Session
  private threadId:string

  constructor(session:Session,threadId:string,events:ViewerEvents) {
    this.events=events
    this.session=session
    this.threadId=threadId
  }

  close():void {
    this.stopped=true
    clearTimeout(this.timer)
    clearTimeout(this.deadline)
    this.nextFrame=undefined
    const connection=this.socket
    this.socket=undefined
    connection?.close().catch(()=>{})
    this.httpRequest?.destroy()
    this.httpRequest=undefined
  }

  private fail(message:string):void {
    if (this.stopped) return
    this.close()
    this.events.failed(message)
  }

  async send(input:ViewerMessage):Promise<void> {
    if (this.stopped || !this.socket) return
    try {
      if (!await this.socket.send(JSON.stringify(input))) this.fail('预览通道已断开')
    } catch (_) { this.fail('预览通道已断开') }
  }

  private async decode(data:ArrayBuffer):Promise<void> {
    if (this.stopped) return
    if (this.decoding) { this.nextFrame=data; return }
    this.decoding=true
    try {
      const imageMap=await readFrame(data)
      if (this.stopped) await imageMap.release()
      else {
        clearTimeout(this.deadline)
        this.events.frame(imageMap)
      }
    } catch (_) { this.fail('无法解码预览画面') }
    finally {
      this.decoding=false
      const latest=this.nextFrame
      this.nextFrame=undefined
      if (!this.stopped && latest) this.decode(latest)
    }
  }

  async connect(choice:ViewerChoice):Promise<void> {
    if (this.stopped || !pairedViewerOrigin(this.session.origin)) { this.fail('仅可通过当前配对的 HTTPS Studio 查看'); return }
    try {
      const ticket=await previewTicket(this.session)
      if (this.stopped) return
      const endpoint=viewerEndpoint(this.session.origin,this.threadId,choice,ticket)
      if (!choice.tabId) {
        await this.deviceFrame(endpoint)
        if (!this.stopped) this.timer=setTimeout(() => { this.connect(choice) },850)
        return
      }
      const ws=webSocket.createWebSocket()
      this.socket=ws
      this.deadline=setTimeout(() => { this.fail('预览长时间没有返回画面') },18000)
      ws.on('message',(error:BusinessError,data:string|ArrayBuffer) => {
        if (this.stopped || ws!==this.socket) return
        if (error) { this.fail('网页画面连接失败'); return }
        if (typeof data==='string') this.events.text(data)
        else {
          if (data.byteLength>maxFrame) { this.fail('单帧画面过大'); return }
          this.send({type:'ack'})
          if (data.byteLength) this.decode(data)
        }
      })
      ws.on('close',() => { this.fail('网页预览连接已断开') })
      ws.on('error',() => { this.fail('无法连接网页流，请检查预览权限') })
      if (!await ws.connect(endpoint)) this.fail('无法打开网页预览')
    } catch (_) { this.fail('无法建立预览，请刷新连接或查看授权') }
  }

  private async deviceFrame(endpoint:string):Promise<void> {
    const connection=http.createHttp()
    this.httpRequest=connection
    try {
      const result=await connection.request(endpoint,{method:http.RequestMethod.GET,maxRedirects:0,usingCache:false,
        connectTimeout:6000,readTimeout:12000,maxLimit:maxFrame,expectDataType:http.HttpDataType.ARRAY_BUFFER})
      if (this.stopped) return
      if (result.responseCode!==200 || !(result.result instanceof ArrayBuffer)) throw new Error('未收到设备画面')
      const data=new Uint8Array(result.result)
      if (data.byteLength<8 || data[0]!==137 || data[1]!==80 || data[2]!==78 || data[3]!==71) throw new Error('设备画面无效')
      await this.decode(result.result)
    } finally {
      if (this.httpRequest===connection) {
        this.httpRequest=undefined
        connection.destroy()
      }
    }
  }

  async openLocal(link:LoopbackLink,sources:ViewerChoice[]):Promise<void> {
    if (this.stopped || !pairedViewerOrigin(this.session.origin)) { this.fail('请先完成 Studio 配对'); return }
    try {
      const ticket=await previewTicket(this.session)
      if (this.stopped) return
      const address=studioTunnel(this.session.origin,link,sources,ticket)
      const socket=webSocket.createWebSocket()
      this.socket=socket
      let raw=''
      let sent=false
      this.deadline=setTimeout(() => { this.fail('本地服务没有回复，请确认隧道是否开启') },16000)
      socket.on('open',() => {
        if (sent || this.stopped) return
        sent=true
        const request=util.TextEncoder.create().encodeInto(readPreviewPage(link))
        socket.send(request.buffer as ArrayBuffer).then((accepted:boolean) => {
          if (!accepted) this.fail('无法打开本地预览')
        }).catch(() => { this.fail('本地预览请求失败') })
      })
      socket.on('message',(error:BusinessError,bytes:string | ArrayBuffer) => {
        if (this.stopped) return
        if (error || typeof bytes==='string' || raw.length+bytes.byteLength>1024*1024) {
          this.fail('本地页面未返回可预览的正文或超过 1 MB')
          return
        }
        raw+=byteString(bytes)
      })
      socket.on('close',() => {
        if (this.stopped) return
        try {
          const body=htmlBytes(previewBody(raw))
          const text=util.TextDecoder.create('utf-8').decodeToString(body)
          const blocks=staticDocument(text)
          this.close()
          this.events.content(blocks)
        } catch (e) { this.fail('本地服务未返回有效网页，可能已关闭、跳转或隧道受限') }
      })
      socket.on('error',() => { this.fail('本地隧道连接失败，检查 Studio 是否允许预览') })
      if (!await socket.connect(address)) this.fail('无法建立本地预览隧道')
    } catch (_) { this.fail('无法连接本地服务，请检查权限或当前地址') }
  }
}
