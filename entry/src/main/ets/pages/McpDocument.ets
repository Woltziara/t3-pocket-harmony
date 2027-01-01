import { webview } from '@kit.ArkWeb'
import { util } from '@kit.ArkTS'
import { Session, EmbeddedTool } from '../Wire'
import { toolDocument, studioRead } from '../Studio'

interface ResourceEvent { seq:number; uri:string }
interface ResourceScope { threadId:string; itemId:string; uri:string }
interface ResourceReply { seq:number; data?:Object }

@Component
export struct McpDocument {
  @Prop @Watch('invalidate') app:EmbeddedTool
  @Prop @Watch('invalidate') itemId:string=''
  @Prop @Watch('invalidate') threadId:string
  @Prop @Watch('invalidate') session:Session
  @Prop @Watch('activityChanged') active:boolean
  @State allowRead:boolean=false
  @State expanded:boolean=false
  @State message:string=''
  @State loading:boolean=false
  private renderer:webview.WebviewController=new webview.WebviewController()
  private generation:number=0
  private initialized:boolean=false
  private channel?:webview.WebMessagePort=undefined

  clearChannel():void {
    try { this.channel?.close() } catch (_) {}
    this.channel=undefined
  }

  async resource(raw:string,rev:number,channel:webview.WebMessagePort):Promise<void> {
    if (!this.allowRead || this.channel!==channel || raw.length>32768 || !this.active || !this.expanded || !this.itemId || this.generation!==rev) return
    try {
      const event=JSON.parse(raw) as ResourceEvent
      if (!Number.isSafeInteger(event.seq) || typeof event.uri!=='string' || !event.uri.trim() || event.uri.length>4096) return
      const request:ResourceScope={threadId:this.threadId,itemId:this.itemId,uri:event.uri}
      const reply:ResourceReply={seq:event.seq}
      try { reply.data=await studioRead(this.session,'mcpApps.readResource',request) } catch (_) {}
      if (this.generation!==rev || !this.active || !this.expanded || this.channel!==channel) return
      const encoded=JSON.stringify(reply)
      channel.postMessageEvent(encoded.length>1048576?JSON.stringify({seq:event.seq}):encoded)
    } catch (_) { /* Requests expire when the document closes. */ }
  }

  invalidate():void {
    this.clearChannel()
    this.generation++
    this.initialized=false
    this.allowRead=false
    this.expanded=false
    this.message=''
    this.loading=false
  }
  activityChanged():void { if (!this.active) this.invalidate() }
  aboutToDisappear():void { this.invalidate() }

  async start():Promise<void> {
    if (this.loading || !this.active || !this.expanded || !this.initialized || !this.threadId) return
    this.clearChannel()
    const rev=++this.generation
    this.message=''
    this.loading=true
    try {
      const data=await toolDocument(this.session,this.app.attachmentId,this.app.tool,util.generateRandomUUID())
      if (this.generation!==rev || !this.expanded || !this.active) return
      if (this.itemId && this.allowRead) {
        const pair=this.renderer.createWebMessagePorts()
        const local=pair[0]
        this.channel=local
        local.onMessageEvent((body:webview.WebMessage) => {
          if (typeof body==='string') this.resource(body,rev,local)
        })
        this.renderer.postMessage('pocket-resources',[pair[1]],'*')
      }
      const args=JSON.stringify(data).replace(/\u2028/g,'\\u2028').replace(/\u2029/g,'\\u2029')
      await this.renderer.runJavaScript('mountDocument.apply(null,'+args+')')
    } catch(e) {
      if (this.generation===rev) this.message='无法验证此工具文档，原始输出仍可查看'
    } finally { if (this.generation===rev) this.loading=false }
  }

  @Builder
  fullscreen() {
    Column({space:8}) {
      Row({space:10}) {
        Button('‹').width(44).height(44).backgroundColor(Color.Transparent).fontColor($r('app.color.ui_text'))
          .accessibilityText('退出全屏').onClick(()=>this.invalidate())
        Text(this.app.server+' · '+this.app.tool).fontSize(17).maxLines(1).layoutWeight(1).fontColor($r('app.color.ui_text'))
        if (this.itemId && !this.allowRead) {
          Button('允许读取资源').fontSize(13).height(42).enabled(this.initialized && !this.loading)
            .onClick(()=> {
              this.allowRead=true
              this.start()
            })
        }
        Button('重新加载').height(42).enabled(this.initialized && !this.loading)
          .onClick(()=>this.start())
      }.width('100%').padding(8)
      if (this.loading) LoadingProgress().height(32).width(32)
      if (this.message) Text(this.message).fontColor($r('app.color.ui_muted'))
      Web({src:$rawfile('mcp-host.html'),controller:this.renderer})
        .javaScriptAccess(true).blockNetwork(true).fileAccess(false).domStorageAccess(false)
        .allowWindowOpenMethod(false).multiWindowAccess(false).geolocationAccess(false)
        .onPageEnd(()=>{ if (!this.initialized && this.expanded) {this.initialized=true;this.start()} })
        .width('100%').layoutWeight(1)
    }.backgroundColor($r('app.color.ui_canvas')).width('100%').height('100%')
  }
  build() {
    Button('打开工具 · '+this.app.tool).height(44).fontSize(14).id('app-tool-'+this.app.tool).enabled(this.active)
      .onClick(()=>{this.expanded=true})
      .bindContentCover($$this.expanded,this.fullscreen(),{modalTransition:ModalTransition.NONE,onDisappear:()=>this.invalidate()})
  }
}
