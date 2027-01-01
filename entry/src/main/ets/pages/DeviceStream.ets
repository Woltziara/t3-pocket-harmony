import { image } from '@kit.ImageKit'
import streamCodec from 'libdevicestream.so'
import { DeviceH264, CodecPacket } from './DeviceStreamProtocol'
import { Session } from '../Wire'
import { ViewerChoice } from './PreviewProtocol'
import { ViewerEvents, PreviewTransport } from './ThreadPreviewTransport'
import { BookBlock } from '../BookPreview'
import { DeviceStreamChannel, StreamEvents } from './DeviceStreamChannel'
import { DeviceScreen, DevicePoint, deviceRotation, rawDevicePoint, nextDirection } from './DeviceStreamProtocol'

@Component
export struct DeviceStream {
  @Prop @Watch('changed') session:Session
  @Prop @Watch('changed') threadId:string
  @Prop @Watch('changed') choice:ViewerChoice
  @State status:string='正在连接设备'
  @State picture?:image.PixelMap=undefined
  @State live:boolean=false
  @State input:boolean=false
  @State text:string=''
  @State fallback:boolean=false
  @State widthVp:number=0
  @State heightVp:number=0
  @State aspect:number=1
  private renderer:XComponentController=new XComponentController()
  private decoder:number=0
  private h264:DeviceH264=new DeviceH264()
  private packets:CodecPacket[]=[]
  private bytes:number=0
  private channel?:DeviceStreamChannel=undefined
  private snapshots?:PreviewTransport=undefined
  private screen?:DeviceScreen=undefined
  private connected:boolean=false
  private alive:boolean=false
  private identity:string=''
  private paired:string=''
  private revision:number=0
  private timer:number=-1
  private watchdog:number=-1
  private rendered:number=0
  private finger:number=-1
  private last:DevicePoint={x:0,y:0}
  @State angle:number=0

  aboutToAppear():void { this.alive=true }
  aboutToDisappear():void {
    this.alive=false
    this.stop()
  }

  private stop():void {
    this.revision++
    clearTimeout(this.timer)
    clearTimeout(this.watchdog)
    this.channel?.close()
    this.channel=undefined
    this.snapshots?.close()
    this.snapshots=undefined
    this.input=false
    this.live=false
    this.finger=-1
    this.text=''
    this.releaseVideo()
    this.rendered=0
    this.angle=0
    this.screen=undefined
    const old=this.picture
    this.picture=undefined
    old?.release().catch(()=>{})

  }

  private changed():void { this.restart() }

  private restart(force:boolean=false):void {
    if (!this.alive || !this.connected) return
    const key=JSON.stringify([this.session.origin,this.session.environmentId,this.session.workspaceKey,
      this.threadId,this.choice.key,this.choice.ios,this.choice.serveSimOnly])
    if (!force && this.identity===key && this.paired===this.session.token) return
    this.paired=this.session.token
    this.identity=key
    this.stop()
    this.fallback=false
    this.status='正在连接设备'
    this.start(this.revision)
  }

  private async start(version:number):Promise<void> {
    this.watchdog=setTimeout(() => this.finish(version,'等待视频超时',true),12000)
    try {
      const events:StreamEvents={
        video:(tag:number,data:Uint8Array) => this.frame(version,tag,data),
        screen:(screen:DeviceScreen) => {
          if (version!==this.revision) return
          this.screen=screen
          this.finger=-1
          this.live=false
          this.status='正在同步方向'
        },
        input:(enabled:boolean) => {
          if (version!==this.revision) return
          this.input=enabled
          if (!enabled) this.finger=-1
          if (this.live) this.status=enabled?'实时 · 可操作':'实时 · 控制未连接'
        },
        stopped:(reason:string,sample:boolean) => this.finish(version,reason,sample)
      }
      this.channel=new DeviceStreamChannel(this.session,this.threadId,this.choice,events)
      this.channel.start()
      this.inspect(version)
    } catch (_) { this.finish(version,'解码器不可用',true) }
  }

  private releaseVideo():void {
    if (this.decoder>0) streamCodec.close(this.decoder)
    this.decoder=0
    this.packets=[]
    this.bytes=0
    this.h264=new DeviceH264()
  }

  private frame(version:number,tag:number,data:Uint8Array):void {
    if (version!==this.revision) return
    if (tag===5) {
      this.live=false
      this.finger=-1
      this.rendered=0
      this.status='正在重新连接视频'
      this.releaseVideo()
      return
    }
    try {
      if (data.length>8*1024*1024) throw new Error('视频数据过大')
      for (const packet of this.h264.parse(tag,data)) {
        if (this.packets.length>=32 || this.bytes+packet.bytes.length>16*1024*1024) {
          this.finish(version,'视频负载过大',true)
          return
        }
        this.bytes+=packet.bytes.length
        this.packets.push(packet)
      }
    } catch (_) { this.finish(version,'视频封装无效',true) }
  }

  private inspect(version:number):void {
    if (version!==this.revision) return
    try {
      const screen=this.screen
      const angle=screen ? deviceRotation(screen,!!this.choice.ios && !this.choice.serveSimOnly) : 0
      if (!this.decoder && this.packets.length) {
        this.decoder=streamCodec.open(this.renderer.getXComponentSurfaceId(),screen?.width || 1280,screen?.height || 720)
        if (this.decoder<=0) {
          this.finish(version,'系统解码器启动失败 '+this.decoder,true)
          return
        }
      }
      if (!this.decoder) {
        this.timer=setTimeout(() => this.inspect(version),25)
        return
      }
      while (this.packets.length) {
        const head=this.packets[0]
        const result=streamCodec.push(this.decoder,head.bytes,head.kind)
        if (result===0) break
        if (result<0) { this.finish(version,'视频输入失败 '+result,true);return }
        this.bytes-=head.bytes.length
        this.packets.shift()
      }
      const values=streamCodec.poll(this.decoder)
      const count=values[0]
      const width=values[1]
      const height=values[2]
      if (values.length!==3 || count<0) { this.finish(version,'视频输出失败 '+count,true);return }
      if (count>0 && screen===this.screen && width>0 && height>0) {
        if (this.rendered!==count) {
          this.rendered=count
          clearTimeout(this.watchdog)
          this.watchdog=setTimeout(() => this.finish(version,'设备画面停止更新',true),30000)
        }
        this.angle=angle
        this.aspect=Math.abs(angle)===90 ? height/width : width/height
        this.live=true
        this.status=this.input?'实时 · 可操作':'实时 · 只读或控制未连接'
      }
      this.timer=setTimeout(() => this.inspect(version),16)
    } catch (_) { this.finish(version,'视频渲染中断',true) }
  }

  private finish(version:number,reason:string,sample:boolean):void {
    if (version!==this.revision) return
    this.stop()
    this.status=reason
    if (!sample) return
    this.fallback=true
    const token=this.revision
    const events:ViewerEvents={
      frame:(picture:image.PixelMap) => {
        if (token!==this.revision) { picture.release().catch(()=>{}); return }
        const last=this.picture
        this.picture=picture
        last?.release().catch(()=>{})
        this.status=reason+' · 只读截图'
      },
      text:(_:string) => {},
      content:(_:BookBlock[]) => {},
      failed:(error:string) => {
        if (token!==this.revision) return
        this.stop()
        this.status=error
      }
    }
    this.snapshots=new PreviewTransport(this.session,this.threadId,events)
    this.snapshots.connect(this.choice)
  }

  private touch(event:TouchEvent):void {
    if (!this.live || !this.input) return
    const point=event.changedTouches[0] || event.touches[0]
    const width=Math.min(this.widthVp,this.heightVp*this.aspect)
    const height=width/this.aspect
    if (!width || !height) return
    let phase='move'
    if (event.type===TouchType.Down) {
      if (this.finger>=0 || !point) return
      if (Math.abs(point.x-this.widthVp/2)>width/2 || Math.abs(point.y-this.heightVp/2)>height/2) return
      this.finger=point.id
      phase='begin'
    }
    if (this.finger<0 || (point && point.id!==this.finger && event.type!==TouchType.Cancel)) return
    if (point && event.type!==TouchType.Cancel) {
      const x=Math.max(0,Math.min(1,0.5+(point.x-this.widthVp/2)/width))
      const y=Math.max(0,Math.min(1,0.5+(point.y-this.heightVp/2)/height))
      this.last=rawDevicePoint(x,y,this.angle)
    }
    if (event.type===TouchType.Up || event.type===TouchType.Cancel) {
      phase='end'
      this.finger=-1
    }
    if (this.choice.ios) this.channel?.send(JSON.stringify({type:phase,x:this.last.x,y:this.last.y}),3)
    else this.channel?.send(JSON.stringify({type:'touch',action:phase==='begin'?'down':phase==='end'?'up':'move',
      x:this.last.x,y:this.last.y}))
  }

  private button(name:string):void {
    if (!this.live || !this.input) return
    if (name==='rotate') {
      if (this.screen) this.channel?.send(JSON.stringify({orientation:nextDirection(this.screen)}),7)
    } else if (this.choice.ios) this.channel?.send(JSON.stringify({button:name==='recents'?'app_switcher':name}),4)
    else this.channel?.send(JSON.stringify({type:name}))
  }

  @Builder
  control(label:string,name:string) {
    Button(label).id('device-'+name).fontSize(14).height(44).layoutWeight(1).enabled(this.live && this.input)
      .onClick(() => this.button(name))
  }

  build() {
    Column({space:6}) {
      Row({space:8}) {
        Text(this.status).id('device-status').fontSize(13).fontColor($r('app.color.ui_muted')).layoutWeight(1)
        Button('重连').id('device-reconnect').fontSize(13).height(44).onClick(() => this.restart(true))
      }.width('100%')
      Stack() {
        XComponent({id:'device-video',type:XComponentType.SURFACE,controller:this.renderer})
          .width(Math.max(1,Math.min(this.widthVp,this.heightVp*this.aspect)/(Math.abs(this.angle)===90?this.aspect:1)))
          .height(Math.max(1,Math.min(this.heightVp,this.widthVp/this.aspect)*(Math.abs(this.angle)===90?this.aspect:1)))
          .rotate({angle:this.angle})
          .onLoad(() => { this.connected=true; this.restart(true) })
          .onDestroy(() => { this.connected=false; this.stop() })
          .opacity(this.live?1:0)
        if (this.picture) {
          Image(this.picture).width('100%').height('100%').objectFit(ImageFit.Contain)
        }
        Column().id('device-touch').width('100%').height('100%').hitTestBehavior(HitTestMode.Block)
          .onTouch((event:TouchEvent) => this.touch(event))
      }.width('100%').layoutWeight(1).clip(true)
        .onAreaChange((_:Area,area:Area) => {
          this.widthVp=Number(area.width)
          this.heightVp=Number(area.height)
        })
      if (!this.fallback) {
        Row({space:6}) {
          if (!this.choice.ios || this.choice.serveSimOnly) { this.control('返回','back') }
          this.control('主屏幕','home')
          this.control('多任务','recents')
          if (this.choice.ios && !this.choice.serveSimOnly) { this.control('旋转','rotate') }
        }.width('100%')
        if (!this.choice.ios) {
          Row({space:6}) {
            TextInput({text:this.text,placeholder:'发送到设备'}).maxLength(75).layoutWeight(1)
              .enabled(this.live && this.input).onChange((value:string) => { this.text=value })
            Button('发送').height(44).enabled(this.live && this.input && !!this.text).onClick(() => {
              this.channel?.send(JSON.stringify({type:'text',text:this.text}))
              this.text=''
            })
          }.width('100%')
        }
      }
    }.width('100%')
  }
}
