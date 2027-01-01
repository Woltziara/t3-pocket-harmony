import { http, webSocket } from '@kit.NetworkKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { previewTicket, sessionPermissions } from '../Studio'
import { Session } from '../Wire'
import { ViewerChoice, viewerEndpoint } from './PreviewProtocol'
import { DevicePackets, DeviceScreen, streamPath } from './DeviceStreamProtocol'

export interface StreamEvents {
  video:(tag:number,data:Uint8Array)=>void
  screen:(screen:DeviceScreen)=>void
  input:(enabled:boolean)=>void
  stopped:(reason:string,fallback:boolean)=>void
}

export class DeviceStreamChannel {
  private socket?:webSocket.WebSocket=undefined
  private request?:http.HttpRequest=undefined
  private closed:boolean=false
  private admitted:boolean=false
  private unavailable:boolean=false
  private reconnect:number=-1
  private failures:number=0
  private events:StreamEvents
  private session:Session
  private threadId:string
  private choice:ViewerChoice

  constructor(session:Session,threadId:string,choice:ViewerChoice,events:StreamEvents) {
    this.session=session
    this.threadId=threadId
    this.choice=choice
    this.events=events
  }

  close():void {
    this.closed=true
    clearTimeout(this.reconnect)
    this.releaseInput()
    this.request?.destroy()
    this.request=undefined
  }

  private fail(reason:string,fallback:boolean):void {
    if (this.closed) return
    this.close()
    this.events.stopped(reason,fallback)
  }

  private async endpoint(video:boolean):Promise<string> {
    const ticket=await previewTicket(this.session)
    const checked=viewerEndpoint(this.session.origin,this.threadId,this.choice,ticket)
    return streamPath(checked,this.choice.deviceId || '',!!this.choice.ios,video)
  }

  async start():Promise<void> {
    try {
      const scopes=await sessionPermissions(this.session)
      if (this.closed) return
      if (!scopes.includes('orchestration:read')) {
        this.fail('缺少会话读取权限',false)
        return
      }
      if (this.choice.ios) this.readVideo()
      if (scopes.includes('orchestration:operate')) this.openInput()
      else if (!this.choice.ios) this.fail('当前配对只读',true)
    } catch (_) { this.fail('无法确认配对权限',false) }
  }

  private async readVideo():Promise<void> {
    try {
      const url=await this.endpoint(true)
      if (this.closed) return
      const reader=http.createHttp()
      this.request=reader
      const packets=new DevicePackets()
      reader.on('dataReceive',(raw:ArrayBuffer) => {
        if (this.closed) return
        try {
          for (const packet of packets.push(new Uint8Array(raw))) {
            if (this.closed) return
            if (packet.tag===7) { this.fail('设备租约已结束',false); return }
            if (packet.tag>=1 && packet.tag<=3) this.events.video(packet.tag,packet.data)
          }
        } catch (_) { this.fail('视频数据无效',true) }
      })
      reader.on('dataEnd',() => this.fail('视频连接已断开',true))
      const status=await reader.requestInStream(url,{method:http.RequestMethod.GET,maxRedirects:0,
        usingCache:false,connectTimeout:6000,readTimeout:0})
      if (status===401 || status===403) this.fail('请刷新配对授权',false)
      else if (status===410) this.fail('设备租约已结束',false)
      else this.fail('视频传输结束',true)
    } catch (_) { this.fail('无法接收视频',true) }
  }

  private releaseInput():void {
    const socket=this.socket
    this.socket=undefined
    this.admitted=false
    this.unavailable=false
    socket?.close().catch(()=>{})
  }

  private lost(socket:webSocket.WebSocket,code:number):void {
    if (socket!==this.socket || this.closed) return
    this.releaseInput()
    this.events.input(false)
    if (code===4001) { this.fail('设备租约已结束',false); return }
    if (!this.choice.ios) { this.fail('设备连接已断开',true); return }
    if (code===4401 || code===1008 || this.failures>=4) return
    this.reconnect=setTimeout(() => this.openInput(),700*Math.pow(2,this.failures++))
  }

  private async openInput():Promise<void> {
    if (this.closed) return
    const ws=webSocket.createWebSocket()
    this.socket=ws
    try {
      const url=await this.endpoint(false)
      if (this.closed || ws!==this.socket) return
      ws.on('open',() => {
        if (!this.closed && ws===this.socket && !this.choice.ios) {
          this.admitted=true
          this.events.input(true)
        }
      })
      ws.on('message',(error:BusinessError,data:string|ArrayBuffer) => {
        if (this.closed || ws!==this.socket) return
        if (error) { this.lost(ws,0); return }
        if (typeof data==='string') {
          if (!this.choice.ios && data.length<4096) {
            try {
              const signal=JSON.parse(data) as StreamSignal
              if (signal.type==='video-session') {
                this.events.video(5,new Uint8Array(0))
                this.send('{"type":"reset-video","ack":false}')
              }
            } catch (_) {}
          }
          return
        }
        if (!this.choice.ios) this.events.video(0,new Uint8Array(data))
        else this.config(new Uint8Array(data))
      })
      ws.on('close',(_:BusinessError,result:webSocket.CloseResult) => this.lost(ws,result?.code || 0))
      ws.on('error',() => this.lost(ws,0))
      if (!await ws.connect(url)) this.lost(ws,0)
    } catch (_) { this.lost(ws,0) }
  }

  private config(bytes:Uint8Array):void {
    if (bytes[0]===0x83) {
      this.admitted=true
      this.failures=0
    } else if (bytes[0]===0x82 && bytes.length<65536) {
      try {
        const screen=JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes.subarray(1))) as DeviceScreen
        if (!Number.isFinite(screen.width) || !Number.isFinite(screen.height) ||
          screen.width<=0 || screen.height<=0 || !['portrait','portrait_upside_down','landscape_left','landscape_right']
          .includes(screen.orientation)) return
        this.unavailable=screen.inputUnavailable===true
        this.events.screen(screen)
      } catch (_) { return }
    } else return
    this.events.input(this.admitted && !this.unavailable)
  }

  async send(json:string,tag:number=0):Promise<void> {
    const ws=this.socket
    if (this.closed || !ws || !this.admitted || this.unavailable) return
    try {
      if (tag) {
        const body=util.TextEncoder.create().encodeInto(json)
        const packet=new Uint8Array(body.length+1)
        packet[0]=tag
        packet.set(body,1)
        if (!await ws.send(packet.buffer as ArrayBuffer)) this.lost(ws,0)
      } else if (!await ws.send(json)) this.lost(ws,0)
    } catch (_) { this.lost(ws,0) }
  }
}

interface StreamSignal { type:string }
