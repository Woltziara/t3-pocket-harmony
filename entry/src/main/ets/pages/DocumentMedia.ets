import { mediaKind, imageFrame, documentTarget, markdownLink } from '../Markdown'
import { workspaceAsset } from '../Studio'
import { Session } from '../Wire'

@Component
export struct DocumentMedia {
  @Prop session: Session
  @Prop threadId: string = ''
  @Prop root: string
  @Prop documentPath: string
  @Prop literalFile:boolean = false
  @Prop @Watch('fileChanged') href: string
  @Prop label: string
  @Prop embedded: boolean
  @State uri: string = ''
  @State failed: boolean = false
  @State expanded: boolean = false
  @State prepared: boolean = false
  @State loading: boolean = false
  @State imageWidth: number = 0
  @State imageHeight: number = 0
  @State available: number = 0
  private generation: number = 0

  aboutToAppear(): void {
    // Android's Direct branch sends the original URI to the native media view.
    // Keep it separate from Studio asset resolution, including for signed CDN queries.
    if (this.embedded) this.load(false)
  }
  aboutToDisappear(): void { this.generation++ }
  fileChanged():void {
    if (!this.literalFile) return
    this.generation++
    this.expanded=false
    this.uri=''
    this.imageWidth=0
    this.imageHeight=0
    this.load(false)
  }
  isVideo(): boolean {
    if (this.literalFile) return mediaKind(this.href)==='video'
    return documentTarget(this.root,this.documentPath,this.href,this.embedded)?.kind === 'video'
  }
  async load(open: boolean): Promise<void> {
    const target = documentTarget(this.root,this.documentPath,this.href,this.embedded)
    if (!this.literalFile && (!target || (target.kind !== 'image' && target.kind !== 'video'))) {
      this.failed = true
      return
    }
    const request = ++this.generation
    this.prepared = false
    this.loading = true
    this.failed = false
    try {
      const path=this.literalFile ? this.href : target?.path || ''
      const url = !this.literalFile && markdownLink(path) ? path :
        await workspaceAsset(this.session,this.root,path,this.threadId)
      if (request !== this.generation) return
      this.uri = url
      this.expanded = open
    } catch (_) {
      if (request === this.generation) this.failed = true
    } finally {
      if (request === this.generation) this.loading = false
    }
  }
  @Builder
  viewer() {
    Column() {
      Row() {
        Button('关闭').id('media-close').onClick(() => { this.expanded = false })
        Text(this.label).fontColor(Color.White).maxLines(1).layoutWeight(1).margin({left:12})
      }.width('100%').padding(12)
      if (this.failed) {
        Button('重新加载').onClick(() => this.load(true))
      } else if (this.isVideo()) {
        Video({src:this.uri}).width('100%').layoutWeight(1).controls(true).autoPlay(true)
          .id('media-player').onPrepared(() => { this.prepared = true })
          .accessibilityText(this.prepared ? '视频已就绪' : '正在载入视频').onError(() => { this.failed = true })
      } else {
        Image(this.uri).objectFit(ImageFit.Contain).width('100%').layoutWeight(1)
          .id('media-expanded').onError(() => { this.failed = true })
      }
    }.width('100%').height('100%').backgroundColor(Color.Black)
  }
  build() {
    Column() {
      if (this.loading) {
        LoadingProgress().height(36).width(36)
      } else if (this.failed) {
        Button('无法加载 · ' + this.label + ' · 重试').onClick(() => this.load(false))
      } else if (this.embedded && this.uri && this.isVideo()) {
        Stack() {
          Video({src:this.uri}).width('100%').height('100%').controls(false).autoPlay(false)
            .muted(true).objectFit(ImageFit.Contain).onError(() => { this.failed = true })
          Button('▶  ' + this.label).id('open-video')
            .fontSize(15).fontColor(Color.White).backgroundColor('#B0000000').height(44)
            .onClick(() => this.load(true))
        }.width('100%').constraintSize({maxWidth:480}).aspectRatio(16/9)
          .backgroundColor(Color.Black).borderRadius(10).clip(true)
      } else if (this.embedded && this.uri && !this.isVideo()) {
        Image(this.uri).objectFit(ImageFit.Contain)
          .width(imageFrame(this.imageWidth,this.imageHeight,this.available)?.width || Math.min(480,this.available || 300))
          .height(imageFrame(this.imageWidth,this.imageHeight,this.available)?.height || Math.min(480,this.available || 300)*9/16)
          .onComplete((event) => {
            if (event && event.width > 0 && event.height > 0) {
              this.imageWidth = event.width
              this.imageHeight = event.height
            }
          })
          .id(markdownLink(this.href) ? (this.imageWidth > 0 ? 'https-embedded-image' : 'https-image-loading') :
            this.threadId ? 'thread-embedded-image' : 'embedded-image').accessibilityText(this.label)
          .onClick(() => { this.expanded = true }).onError(() => { this.failed = true })
      } else {
        Button((this.isVideo() ? '播放视频 · ' : '查看图片 · ') + this.label)
          .id(this.isVideo() ? 'open-video' : 'open-image')
          .onClick(() => this.load(true))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).margin({top:6,bottom:6})
      .onAreaChange((previous: Area,current: Area) => { this.available = Number(current.width) })
      .bindContentCover($$this.expanded,this.viewer(),{modalTransition:ModalTransition.NONE})
  }
}
