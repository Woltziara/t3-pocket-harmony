import { zlib } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { pdfViewManager, PdfView, pdfService } from '@kit.PDFKit'
import { downloadWorkspaceFile, workspaceAsset } from '../Studio'
import { Session } from '../Wire'
import { BookBlock, BookFile, BookSection, bookEntries, bookPackage, bookSections, bookText, staticDocument } from '../BookPreview'

const titleColor=$r('app.color.ui_text')
const noteColor=$r('app.color.ui_muted')
const linkColor=$r('app.color.ui_accent')

function utf8Document(bytes:Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes)
}

async function inflateBook(bytes:ArrayBuffer, expected:number): Promise<ArrayBuffer> {
  const zip=await zlib.createZip()
  const result=new ArrayBuffer(expected+1)
  const stream:zlib.ZStream={}
  let initialized=false
  try {
    initialized=(await zip.inflateInit2(stream,-15))===zlib.ReturnStatus.OK
    if (!initialized) throw new Error('解压初始化失败')
    // ArkTS passes ZStream by value. Read the native counters after inflate.
    stream.nextIn=bytes
    stream.availableIn=bytes.byteLength
    stream.nextOut=result
    stream.availableOut=result.byteLength
    const status=await zip.inflate(stream,zlib.CompressFlushMode.FINISH)
    const counters=await zip.getZStream()
    const output=counters.nextOut || result
    if (!output || status !== zlib.ReturnStatus.STREAM_END || counters.totalOut !== expected ||
      counters.totalIn !== bytes.byteLength) throw new Error('章节解压失败')
    return output.slice(0,expected)
  } catch (_) { throw new Error('无法读取压缩章节') }
  finally {
    if (initialized) {
      try { await zip.inflateEnd(stream) } catch (_) { /* The handle is local to this chapter. */ }
    }
  }
}

@Component
export struct BookReader {
  @Prop session:Session
  @Prop root:string
  @Prop path:string
  @Prop kind:string
  localData?:() => ArrayBuffer | undefined = undefined
  @Prop chapter:number = 0
  onChapter:(index:number) => void = () => {}
  @State loading:boolean = false
  @State error:string = ''
  @State content:BookBlock[] = []
  @State parts:BookSection[] = []
  @State index:number = 0
  @State sound:string = ''
  @State ready:boolean = false
  private controller:pdfViewManager.PdfController = new pdfViewManager.PdfController()
  private bytes?:ArrayBuffer = undefined
  private files:Map<string,BookFile> = new Map()
  private ticket:number = 0
  private scroll:Scroller = new Scroller()

  aboutToAppear():void { this.load() }
  aboutToDisappear():void {
    this.ticket++
    this.files.clear()
    this.bytes=undefined
    if (this.kind === 'pdf') this.controller.releaseDocument()
  }

  async load():Promise<void> {
    if (this.loading) return
    const token=++this.ticket
    let stage='下载文件'
    this.error=''; this.loading=true; this.sound=''; this.ready=false
    try {
      if (this.kind === 'audio') {
        const address=await workspaceAsset(this.session,this.root,this.path)
        if (token===this.ticket) this.sound=address
        return
      }
      const data=this.localData ? this.localData() : await downloadWorkspaceFile(this.session,this.root,this.path)
      if (!data) throw new Error('附件已关闭')
      if (token !== this.ticket) return
      if (this.kind === 'pdf') {
        if (!this.controller.loadDocumentFromMemory) throw new Error('系统版本过低')
        const parsed=await this.controller.loadDocumentFromMemory(data)
        if (token !== this.ticket) { this.controller.releaseDocument(); return }
        if (parsed !== pdfService.ParseResult.PARSE_SUCCESS) {
          this.controller.releaseDocument()
          throw new Error('文档无法打开')
        }
        this.ready=true
      } else if (this.kind === 'html') {
        this.content=staticDocument(utf8Document(new Uint8Array(data)))
        this.ready=true
      } else if (this.kind === 'epub') {
        stage='读取目录'
        const files=bookEntries(data,utf8Document)
        stage='读取容器'
        const container=await bookText(data,files,'META-INF/container.xml',inflateBook,utf8Document)
        stage='查找书目'
        const path=bookPackage(container)
        stage='读取书目'
        const opf=await bookText(data,files,path,inflateBook,utf8Document)
        if (token !== this.ticket) return
        this.bytes=data
        this.files=files
        stage='读取章节顺序'
        this.parts=bookSections(path,opf,files)
        await this.readChapter(Math.max(0,Math.min(this.chapter,this.parts.length-1)))
      }
    } catch (_) {
      if (token===this.ticket) this.error=this.kind==='epub'?'电子书打开失败 · '+stage:'无法打开预览，请核对文件格式和大小，或重新加载'
    } finally {
      if (token===this.ticket) this.loading=false
    }
  }

  async readChapter(target:number):Promise<void> {
    if (!this.bytes || target<0 || target>=this.parts.length) return
    const token=++this.ticket
    this.loading=true
    this.error=''
    try {
      const html=await bookText(this.bytes,this.files,this.parts[target].path,inflateBook,utf8Document)
      if (token!==this.ticket) return
      this.content=staticDocument(html)
      this.index=target
      this.onChapter(target)
      this.ready=true
      setTimeout(() => {
        if (token===this.ticket) this.scroll.scrollTo({xOffset:0,yOffset:0})
      },40)
    } catch (_) {
      if (token===this.ticket) this.error='无法读取本章节，请检查电子书格式'
    } finally {
      if (token===this.ticket) this.loading=false
    }
  }

  build() {
    Column({space:8}) {
      if (this.loading) {
        LoadingProgress().width(40).height(40)
      }
      if (this.error) {
        Text(this.error).fontColor(noteColor).fontSize(14)
        Button('重新加载').id('book-retry').enabled(!this.loading).onClick(() => { this.load() })
      }
      if (this.kind === 'audio' && this.sound && !this.error) {
        Video({src:this.sound}).width('100%').height(94).controls(true).autoPlay(false)
          .id('file-audio').onPrepared(() => { this.ready=true })
          .onError(() => { this.error='音频无法播放，请重试或检查编码' })
        Text(this.ready ? '音频已就绪' : '正在加载音频').fontColor(noteColor).fontSize(13)
      } else if (this.kind === 'pdf' && this.ready) {
        PdfView({controller:this.controller}).width('100%').height(540)
      } else if ((this.kind === 'epub' || this.kind === 'html') && this.ready) {
        if (this.parts.length) {
          Row({space:6}) {
            Button('上一章').height(42).fontSize(14).enabled(!this.loading && this.index>0)
              .onClick(() => { this.readChapter(this.index-1) })
            Text((this.index+1)+' / '+this.parts.length).fontColor(titleColor).textAlign(TextAlign.Center).layoutWeight(1)
            Button('下一章').height(42).fontSize(14).enabled(!this.loading && this.index+1<this.parts.length)
              .onClick(() => { this.readChapter(this.index+1) })
          }.width('100%')
        }
        Text('正文预览 · 已停用脚本和外部资源').fontColor(noteColor).fontSize(13)
        Scroll(this.scroll) {
          Column({space:10}) {
            if (!this.content.length) { Text('未找到可显示的正文').fontColor(noteColor) }
            ForEach(this.content,(block:BookBlock) => {
              Text(block.text).width('100%').fontSize(block.kind==='title' ? 21 : 16)
                .fontFamily(block.kind==='pre' ? 'monospace' : 'sans-serif')
                .fontWeight(block.kind==='title' ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(block.kind==='notice' ? linkColor : titleColor).lineHeight(27).copyOption(CopyOptions.LocalDevice)
            },(block:BookBlock,i:number) => JSON.stringify([i,block.text]))
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.width('100%').constraintSize({maxHeight:520}).id('file-reading-pane')
      }
    }.width('100%').padding(8)
  }
}
