import { media } from '@kit.MediaKit'
import { readRecording, mediaDuration } from './AuxiliaryPreview'
const primary=$r('app.color.ui_text')
const secondary=$r('app.color.ui_muted')

@Component
export struct AttachmentSound {
  bytes:()=>ArrayBuffer | undefined = () => undefined
  @Prop estimate:number = 0
  @State playhead:number = 0
  @State length:number = 0
  @State running:boolean = false
  @State prepared:boolean = false
  @State failure:boolean = false
  private player?:media.AVPlayer = undefined
  private serial:number = 0
  private dragging:boolean = false

  aboutToAppear(): void { this.prepare() }
  aboutToDisappear(): void { this.release() }

  release():void {
    this.serial++
    const old=this.player
    this.player=undefined
    old?.release().catch(() => {})
    this.running=false; this.prepared=false
    this.playhead=0; this.length=0; this.dragging=false
  }
  reject():void { this.release(); this.failure=true }

  async prepare():Promise<void> {
    this.release()
    this.failure=false
    const token=this.serial
    const bytes=this.bytes()
    if (!bytes?.byteLength) { this.reject(); return }
    try {
      const player=await media.createAVPlayer()
      if (token!==this.serial) { await player.release(); return }
      this.player=player
      player.on('error',() => { if (this.serial===token) this.reject() })
      player.on('timeUpdate',(time:number) => {
        if (this.serial===token && !this.dragging && time>=0) this.playhead=time
      })
      player.on('stateChange',(state:string) => {
        if (token!==this.serial) return
        if (state==='initialized') {
          player.prepare().catch(() => { if (this.serial===token) this.reject() })
        } else if (state==='prepared') {
          this.length=player.duration>0 ? player.duration : this.estimate
          this.prepared=true
        } else if (state==='playing') this.running=true
        else if (state==='paused' || state==='completed') {
          this.running=false
          if (state==='completed') this.playhead=this.length
        } else if (state==='error') this.reject()
      })
      const source=new Uint8Array(bytes)
      const descriptor:media.AVDataSrcDescriptor={fileSize:bytes.byteLength,
        callback:(target:ArrayBuffer,length:number,offset?:number):number => readRecording(source,target,length,offset)}
      player.dataSrc=descriptor
    } catch (_) { if (token===this.serial) this.reject() }
  }
  async toggle():Promise<void> {
    const player=this.player
    if (!player || !this.prepared) return
    try {
      if (this.running) await player.pause()
      else {
        if (player.state==='completed') player.seek(0)
        await player.play()
      }
    } catch (_) { if (player===this.player) this.reject() }
  }

  build() {
    Column({space:12}) {
      if (this.failure) {
        Text('当前音频无法播放').fontColor(secondary)
        Button('重试').onClick(() => { this.prepare() })
      } else if (!this.prepared) {
        LoadingProgress().width(40).height(40)
        Text('准备音频…').fontColor(secondary)
      } else {
        Row({space:8}) {
          Button(this.running?'暂停':'播放').height(44).id('attachment-audio-toggle').onClick(() => { this.toggle() })
          Text(mediaDuration(this.playhead)+' / '+mediaDuration(this.length)).fontSize(16).fontColor(primary).layoutWeight(1)
        }.width('100%')
        Slider({min:0,max:Math.max(1,this.length),value:this.playhead,step:1}).width('100%').enabled(this.length>0)
          .onChange((value:number,mode:SliderChangeMode) => {
            this.dragging=mode===SliderChangeMode.Begin || mode===SliderChangeMode.Moving
            this.playhead=value
            if (!this.dragging) {
              try { this.player?.seek(Math.floor(value)) } catch (_) { this.reject() }
            }
          })
      }
    }.width('100%').padding(12)
  }
}
