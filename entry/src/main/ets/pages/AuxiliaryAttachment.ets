import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'
import { downloadAttachment } from '../Studio'
import { Session, PhotoInfo, TimelineEntry } from '../Wire'
import { AttachmentSound } from './AttachmentSound'
import { BookReader } from './BookReader'
import { attachmentPreviewKind, attachmentImageSize, attachmentPages, voiceDuration, mediaDuration } from './AuxiliaryPreview'

const ink = $r('app.color.ui_text')
const accent = $r('app.color.ui_accent')
const paper = $r('app.color.ui_canvas')
const fill = $r('app.color.ui_fill')

@Component
export struct AuxiliaryAttachment {
  @Prop @Watch('resetPreview') session: Session
  @Prop @Watch('resetPreview') info: PhotoInfo
  @Prop disabled: boolean = false
  @Prop @Watch('resetPreview') gallery: PhotoInfo[] = []
  @State page:number=0
  @State pages:PhotoInfo[]=[]
  @State mediaKind:string=''
  private input?:ArrayBuffer=undefined
  @State visible: boolean = false
  @State loading: boolean = false
  @State failed: boolean = false
  @State content: string = ''
  @State picture?: image.PixelMap = undefined
  private request: number = 0

  clear(): void {
    this.request++
    this.loading = false
    this.content = ''
    this.mediaKind=''
    this.input=undefined
    const previous=this.picture
    this.picture = undefined
    previous?.release().catch(()=>{})
  }

  resetPreview(): void {
    this.visible = false
    this.pages=[]
    this.page=0
    this.clear()
  }

  aboutToDisappear(): void { this.resetPreview() }

  open():void {
    this.pages=attachmentPages(this.info,this.gallery)
    this.read(this.pages.findIndex((row:PhotoInfo) => row.id===this.info.id))
  }

  async read(index:number=this.page): Promise<void> {
    if (this.disabled || !Number.isInteger(index) || index<0 || index>=this.pages.length) return
    const info=this.pages[index]
    const kind=attachmentPreviewKind(info)
    if (!kind || (this.loading && this.page===index)) return
    this.page=index
    this.clear()
    const token = this.request
    this.visible = true
    this.loading = true
    this.failed = false
    try {
      const data = await downloadAttachment(this.session,info)
      if (token !== this.request || !this.visible) return
      if (kind==='audio' || kind==='pdf' || kind==='epub') {
        this.input=data
        this.mediaKind=kind
      } else if (kind === 'text') {
        const value = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(data))
        if (value.includes('\u0000')) throw new Error('非文本内容')
        this.content = value
      } else {
        const source = image.createImageSource(data)
        try {
          const meta = await source.getImageInfo()
          const scale = attachmentImageSize(meta.size.width,meta.size.height)
          if (token !== this.request || !this.visible) return
          const picture = await source.createPixelMap({
            desiredSize:{width:Math.max(1,Math.round(meta.size.width * scale)),
              height:Math.max(1,Math.round(meta.size.height * scale))}
          })
          if (token === this.request && this.visible) this.picture = picture
          else await picture.release()
        } finally { await source.release() }
      }
    } catch (_) {
      if (token === this.request) this.failed = true
    } finally {
      if (token === this.request) this.loading = false
    }
  }

  @Builder
  preview() {
    Column({space:12}) {
      Row({space:10}) {
        Button('关闭').height(44).onClick(() => { this.visible = false; this.clear() })
        Text(this.pages[this.page]?.name || this.info.name).fontColor(ink).fontSize(16).maxLines(2)
          .textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
      }.width('100%')
      if (this.pages.length>1) {
        Row({space:8}) {
          Button('上一张').height(44).enabled(this.page>0 && !this.disabled).onClick(() => { this.read(this.page-1) })
          Text((this.page+1)+' / '+this.pages.length).fontColor(ink).textAlign(TextAlign.Center).layoutWeight(1)
          Button('下一张').height(44).enabled(this.page+1<this.pages.length && !this.disabled).onClick(() => { this.read(this.page+1) })
        }.width('100%')
      }
      if (this.loading) {
        LoadingProgress().width(40).height(40)
      } else if (this.failed) {
        Text('无法预览附件').fontColor(ink)
        Button('重新加载').enabled(!this.disabled).onClick(() => this.read())
      } else if (this.mediaKind==='audio') {
        AttachmentSound({bytes:() => this.input,estimate:(voiceDuration(this.info) || 0)*1000})
      } else if (this.mediaKind==='pdf' || this.mediaKind==='epub') {
        Scroll() {
          BookReader({session:this.session,root:'',path:this.info.name,kind:this.mediaKind,localData:() => this.input})
        }.width('100%').layoutWeight(1)
      } else if (this.picture) {
        Image(this.picture).objectFit(ImageFit.Contain).width('100%').layoutWeight(1)
          .accessibilityText(this.pages[this.page]?.name || this.info.name)
          .gesture(PanGesture({direction:PanDirection.Horizontal}).onActionEnd((event:GestureEvent) => {
            if (Math.abs(event.offsetX)>48) this.read(this.page+(event.offsetX<0?1:-1))
          }))
      } else {
        Scroll() {
          Text(this.content).copyOption(CopyOptions.InApp).fontColor(ink).fontSize(15)
            .width('100%').wordBreak(WordBreak.BREAK_ALL)
        }.layoutWeight(1).width('100%').align(Alignment.Top)
      }
    }.width('100%').height('100%').padding(16).backgroundColor(paper)
  }

  build() {
    if (attachmentPreviewKind(this.info)) {
      Button(voiceDuration(this.info)!==undefined ?
        '语音 · '+mediaDuration((voiceDuration(this.info) || 0)*1000) : '预览 · ' + this.info.name).height(40).fontSize(14).fontColor(accent).backgroundColor(fill)
        .enabled(!this.disabled && !this.loading).onClick(() => this.open())
        .bindContentCover($$this.visible,this.preview(),{
          modalTransition:ModalTransition.NONE,onDisappear:() => this.clear()
        })
    }
  }
}

@Component
export struct AuxiliaryInspector {
  @Prop lines: TimelineEntry[] = []
  @Prop title: string = ''
  @State expanded: boolean = false

  @Builder
  fullScreen() {
    Column({space:12}) {
      Row({space:10}) {
        Button('返回').height(44).onClick(() => { this.expanded = false })
        Text(this.title).layoutWeight(1).fontSize(17).fontColor(ink).maxLines(2)
          .textOverflow({overflow:TextOverflow.Ellipsis})
      }.width('100%')
      List({space:12}) {
        ForEach(this.lines,(row: TimelineEntry) => {
          ListItem() {
            Column({space:6}) {
              Text(row.type === 'assistant_message' ? '助手' : '你').fontSize(13).fontColor(accent)
              Text(row.text || '〔附件〕').fontSize(16).fontColor(ink).lineHeight(24).copyOption(CopyOptions.InApp)
            }.alignItems(HorizontalAlign.Start).width('100%').padding(12).backgroundColor(fill).borderRadius(10)
          }
        },(row: TimelineEntry) => JSON.stringify([row.messageId,row.type,row.text]))
      }.layoutWeight(1).width('100%')
    }.padding(16).width('100%').height('100%').backgroundColor(paper)
  }

  build() {
    Button('全屏预览').height(40).fontSize(14).fontColor(accent).backgroundColor(fill)
      .onClick(() => { this.expanded = true })
      .bindContentCover($$this.expanded,this.fullScreen(),{modalTransition:ModalTransition.NONE})
  }
}
