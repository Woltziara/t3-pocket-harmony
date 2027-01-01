import { util } from '@kit.ArkTS'
import { Session, PhotoInfo } from '../Wire'
import { draftPreviewKind, voiceDuration } from './AuxiliaryPreview'
import { AttachmentSound } from './AttachmentSound'
import { BookReader } from './BookReader'

@Component
export struct DraftPreview {
  @Prop session:Session
  @Prop info:PhotoInfo
  @Prop uri:string
  // ArkUI @Prop deep copies native buffers into objects without ArrayBuffer slots.
  bytes:()=>ArrayBuffer | undefined=()=>undefined
  @State kind:string=''
  @State text:string=''

  aboutToAppear():void {
    const data=this.bytes()
    if (!data) return
    this.kind=draftPreviewKind(this.info,data.byteLength)
    if (this.kind==='text') {
      try {
        this.text=util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(data))
        if (this.text.includes('\u0000')) this.kind=''
      } catch (_) { this.kind='' }
    }
  }

  build() {
    Column({space:8}) {
      if (this.kind==='image') {
        Image(this.uri).width('100%').height(270).objectFit(ImageFit.Contain)
      } else if (this.kind==='audio') {
        AttachmentSound({bytes:()=>this.bytes(),estimate:(voiceDuration(this.info)||0)*1000})
      } else if (this.kind==='pdf' || this.kind==='epub' || this.kind==='html') {
        Scroll() {
          BookReader({session:this.session,root:'',path:this.info.name,kind:this.kind,
            localData:()=>this.bytes()})
        }.height(360).width('100%')
      } else if (this.kind==='text') {
        Scroll() {
          Text(this.text).fontSize(14).width('100%').fontColor($r('app.color.ui_text'))
            .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.InApp)
        }.width('100%').constraintSize({maxHeight:330})
      } else {
        Text('暂不支持预览此类型或大小的文件').fontColor($r('app.color.ui_muted'))
      }
    }.width('100%')
  }
}
