import { socket, webSocket } from '@kit.NetworkKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { previewTicket } from '../Studio'
import { Session } from '../Wire'
import { ViewerChoice, loopbackLink, studioTunnel } from './PreviewProtocol'
import { LocalWebSocks, LocalWebConnect } from './LocalWebSocks'

// Keep writes serialized even when ArkWeb pipelines its greeting and application bytes,
// or when Studio sends a complete response immediately followed by a close frame.
class LocalWebPipe {
  private decoder:LocalWebSocks=new LocalWebSocks()
  private tunnel?:webSocket.WebSocket=undefined
  private port:number=0
  private closed:boolean=false
  private ending:boolean=false
  private deadline:number=-1
  private buffered:number=0
  private towardWeb:Promise<void>=Promise.resolve()
  private towardStudio:Promise<void>=Promise.resolve()
  private client:socket.TCPSocketConnection
  private session:Session
  private choices:ViewerChoice[]
  private forget:()=>void

  constructor(client:socket.TCPSocketConnection,session:Session,choices:ViewerChoice[],forget:()=>void) {
    this.client=client
    this.session=session
    this.choices=choices
    this.forget=forget
  }

  start():void {
    this.deadline=setTimeout(()=>this.close(),15000)
    this.client.on('close',()=>this.close())
    this.client.on('error',()=>this.close())
    this.client.on('message',(info:socket.SocketMessageInfo)=>{
      if (this.closed || this.ending) return
      try {
        if (this.port) { this.upload(info.message); return }
        const target=this.decoder.feed(info.message,(bytes:ArrayBuffer)=>this.download(bytes))
        if (target) {
          this.port=target.port
          this.connect(target).catch(()=>this.close())
          if (target.payload.byteLength) this.upload(target.payload)
        }
      } catch (_) { this.close() }
    })
  }

  update(choices:ViewerChoice[]):void {
    this.choices=choices
    if (this.port && !choices.some((row:ViewerChoice)=>loopbackLink(row.address)?.port===this.port)) this.close()
  }

  private async connect(target:LocalWebConnect):Promise<void> {
    const page=loopbackLink('localhost:'+target.port)
    if (!page || !this.choices.some((row:ViewerChoice)=>loopbackLink(row.address)?.port===target.port)) {
      this.close()
      return
    }
    const ticket=await previewTicket(this.session)
    if (this.closed) return
    const endpoint=studioTunnel(this.session.origin,page,this.choices,ticket)
    const ws=webSocket.createWebSocket()
    this.tunnel=ws
    ws.on('open',()=>{
      if (this.closed) return
      clearTimeout(this.deadline)
      this.download(target.reply)
    })
    ws.on('message',(error:BusinessError,data:string|ArrayBuffer)=>{
      if (error || typeof data==='string') this.close()
      else if (data.byteLength) this.download(data)
    })
    ws.on('close',()=>{
      this.ending=true
      this.towardWeb.then(()=>this.close())
    })
    ws.on('error',()=>this.close())
    if (!await ws.connect(endpoint)) this.close()
  }

  private reserve(data:ArrayBuffer):boolean {
    if (this.closed || this.ending) return false
    this.buffered+=data.byteLength
    if (this.buffered>8*1024*1024) this.close()
    return !this.closed
  }

  private download(data:ArrayBuffer):void {
    if (!this.reserve(data)) return
    this.towardWeb=this.towardWeb.then(async ()=>{
      if (!this.closed) await this.client.send({data:data})
      this.buffered-=data.byteLength
    }).catch(()=>this.close())
  }

  private upload(data:ArrayBuffer):void {
    if (!this.reserve(data)) return
    this.towardStudio=this.towardStudio.then(async ()=>{
      if (!this.closed && !this.ending && !await this.tunnel?.send(data)) this.close()
      this.buffered-=data.byteLength
    }).catch(()=>this.close())
  }

  close():void {
    if (this.closed) return
    this.closed=true
    clearTimeout(this.deadline)
    this.forget()
    this.client.close().catch(()=>{})
    this.tunnel?.close().catch(()=>{})
  }
}

export class LocalWebTunnel {
  private server:socket.TCPSocketServer=socket.constructTCPSocketServerInstance()
  private pipes:Map<number,LocalWebPipe>=new Map()
  private stopped:boolean=false
  private listening:boolean=false

  private choices:ViewerChoice[]=[]

  update(choices:ViewerChoice[]):void {
    this.choices=choices
    this.pipes.forEach((pipe:LocalWebPipe)=>pipe.update(choices))
  }

  async start(session:Session,choices:ViewerChoice[],failure:()=>void):Promise<number> {
    this.choices=choices
    this.server.on('error',()=>{if (!this.stopped) failure()})
    this.server.on('connect',(client:socket.TCPSocketConnection)=>{
      if (this.stopped || this.pipes.size>=64) { client.close().catch(()=>{}); return }
      const id=client.clientId
      const pipe=new LocalWebPipe(client,session,this.choices,()=>{ this.pipes.delete(id) })
      this.pipes.set(id,pipe)
      try { pipe.start() } catch (_) { pipe.close() }
    })
    await this.server.listen({address:'127.0.0.1',port:0,family:1})
    this.listening=true
    if (this.stopped) { this.close(); return 0 }
    const local=await this.server.getLocalAddress()
    if (local.address!=='127.0.0.1' || !local.port) throw new Error('无法启用本地代理')
    return local.port
  }

  close():void {
    this.stopped=true
    this.pipes.forEach((pipe:LocalWebPipe)=>pipe.close())
    this.pipes.clear()
    if (this.listening) {
      this.listening=false
      this.server.close().catch(()=>{})
    }
  }
}
