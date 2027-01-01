import { Session, History, TimelineEntry, timeline } from '../Wire'
import { subscribe, fetchFeed, studioRead } from '../Studio'

interface PeerInput { environmentId:string; threadId:string }
interface PageInput extends PeerInput { cursor:string }
interface OlderPage extends History { nextCursor?:string }
const ink=$r('app.color.ui_text')
const grey=$r('app.color.ui_muted')
const canvas=$r('app.color.ui_canvas')
const fill=$r('app.color.ui_fill')
const accent=$r('app.color.ui_accent')

@Component
export struct PeerThread {
  @Prop session:Session
  @Prop environment:string
  @Prop targetId:string
  @Prop title:string
  @State rows:TimelineEntry[]=[]
  @State status:string=''
  @Link full:boolean
  @State loading:boolean=false
  @State cursor:string=''
  @State dirty:boolean=false
  @State filter:string=''
  private revision:number=0
  private timeout:number=-1
  private stop?:() => void
  exit:()=>void=()=>{}
  openThread:(id:string)=>void=()=>{}

  aboutToAppear():void { this.reload() }
  aboutToDisappear():void { clearTimeout(this.timeout); this.revision++; this.stop?.() }

  async reload():Promise<void> {
    const token=++this.revision
    this.stop?.()
    clearTimeout(this.timeout)
    this.cursor=''
    this.dirty=false
    this.loading=true
    this.status='正在读取会话…'
    if (!this.environment) {
      try {
        const feed=await fetchFeed(this.session,this.targetId,true)
        if (this.revision!==token) return
        this.rows=feed.lines
        this.status=this.rows.length ? '' : '当前会话暂无内容'
      } catch(e) {
        if (this.revision===token) this.status='无法加载会话，请重试'
      } finally { if (this.revision===token) this.loading=false }
      return
    }
    const input:PeerInput={environmentId:this.environment,threadId:this.targetId}
    this.timeout=setTimeout(() => {
      if (token!==this.revision || !this.loading) return
      this.stop?.()
      this.loading=false
      this.status='读取超时，检查关联环境后刷新'
    },20000)
    this.stop=subscribe(this.session,'peerLinks.subscribeThread',input,(o:Object)=>{
      if (this.revision!==token) return
      const packet=o as History
      if (packet.kind==='snapshot') {
        clearTimeout(this.timeout)
        if (packet.projection?.thread?.id!==this.targetId) {
          this.status='响应中的会话不匹配'
          this.loading=false
          return
        }
        try {
          const next=timeline(packet,this.targetId)
          this.rows=next
          this.cursor=packet.hasMoreHistory ? packet.historyCursor || '' : ''
          this.loading=false
          this.status=next.length ? '' : '当前会话暂无记录'
          this.dirty=false
        } catch(err) {
          this.loading=false
          this.status='会话内容暂时无法解析'
        }
      } else if (packet.kind==='event') this.dirty=true
    },()=>{
      if (this.revision===token) {
        this.loading=false
        this.status=this.rows.length ? '已断开 · 保留下次刷新前的记录' : '无法读取关联会话，请检查 Studio 的环境连接'
      }
    })
  }

  async older():Promise<void> {
    if (!this.cursor || !this.environment || this.loading) return
    const revision=this.revision
    const page:PageInput={environmentId:this.environment,threadId:this.targetId,cursor:this.cursor}
    this.loading=true
    try {
      const more=await studioRead(this.session,'peerLinks.threadHistoryPage',page) as OlderPage
      if (this.revision!==revision || page.cursor!==this.cursor) return
      const seen=new Set<string>(this.rows.map((item:TimelineEntry)=>item.key))
      const additional=timeline(more,this.targetId).filter((r:TimelineEntry)=>!seen.has(r.key))
      this.rows=additional.concat(this.rows)
      this.cursor=more.hasMoreHistory && more.nextCursor!==page.cursor ? more.nextCursor || '' : ''
      this.status=''
    } catch(err) {
      if (revision===this.revision) this.status='读取较早记录失败，请重试'
    } finally { if (revision===this.revision) this.loading=false }
  }

  result():TimelineEntry[] {
    const term=this.filter.trim().toLowerCase()
    return term ? this.rows.filter((r:TimelineEntry)=>(r.heading+' '+r.text).toLowerCase().includes(term)) : this.rows
  }

  build() {
    Column({space:8}) {
      Row({space:6}) {
        Button('‹').height(44).width(44).fontSize(22).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText(this.full?'还原检查器':'返回代理列表')
          .onClick(()=>{ if (this.full) this.full=false; else this.exit() })
        Text(this.title).fontSize(18).fontColor(ink).layoutWeight(1).maxLines(2)
        Button(this.full?'还原':'全屏').height(42).backgroundColor(fill).fontColor(ink).id(this.environment?'linked-fullscreen':'inspector-fullscreen')
          .onClick(()=>{ this.full=!this.full })
      }.width('100%')
      Row({space:6}) {
        Text(this.environment ? '关联环境 · 只读' : '当前环境').fontColor(grey).fontSize(13).layoutWeight(1)
        Button(this.dirty?'读取更新':'刷新').fontColor(accent).backgroundColor(fill).height(40)
          .onClick(()=>this.reload()).enabled(!this.loading)
        if (!this.environment) {
          Button('打开会话').height(40).onClick(()=>this.openThread(this.targetId))
        }
      }.width('100%')
      TextInput({text:this.filter,placeholder:'在已加载记录中查找'}).height(42).onChange((term:string)=>{this.filter=term})
      if (this.loading) LoadingProgress().height(30).width(30)
      if (this.status) Text(this.status).fontColor(grey)
      List({space:8}) {
        if (this.cursor) {
          ListItem() { Button('加载更早记录').enabled(!this.loading).onClick(()=>this.older()) }
        }
        ForEach(this.result(),(row:TimelineEntry)=>{
          ListItem() {
            Column({space:5}) {
              Text(row.type==='assistant_message' ? '助手' : row.type==='user_message' ? '你' : row.heading)
                .fontSize(13).fontColor(accent)
              if (row.text) Text(row.text).fontColor(ink).fontSize(16).copyOption(CopyOptions.LocalDevice)
              if (row.diff) Text(row.diff).fontFamily('monospace').fontColor(ink).fontSize(13).copyOption(CopyOptions.LocalDevice)
              if (row.activity) {
                ForEach(row.activity,(entry:TimelineEntry) => {
                  Text(entry.heading+' · '+entry.text).fontColor(grey).fontSize(14).copyOption(CopyOptions.LocalDevice)
                },(entry:TimelineEntry)=>entry.key)
              }
            }.width('100%').padding(12).alignItems(HorizontalAlign.Start).borderRadius(12).backgroundColor(fill)
          }
        },(row:TimelineEntry)=>JSON.stringify(row))
      }.layoutWeight(1).width('100%')
    }.height('100%').width('100%').constraintSize({maxWidth:this.full?'100%':610})
      .padding(12).backgroundColor(canvas)
  }
}
