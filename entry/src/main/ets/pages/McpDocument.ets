import { webview } from '@kit.ArkWeb'
import { util } from '@kit.ArkTS'
import { Session, EmbeddedTool } from '../Wire'
import { toolDocument, studioMcp } from '../Studio'

import { DocumentHost, DocumentRequest, documentRequest } from './McpRequest'

@Component
export struct McpDocument {
  @Prop @Watch('invalidate') app:EmbeddedTool
  @Prop @Watch('invalidate') itemId:string=''
  @Prop @Watch('invalidate') threadId:string
  @Prop @Watch('invalidate') conversationThreadId:string
  @Prop @Watch('invalidate') session:Session
  @Prop @Watch('activityChanged') active:boolean
  @State allowRead:boolean=false
  @State expanded:boolean=false
  @State message:string=''
  @State loading:boolean=false
  @State promptTitle:string=''
  @State promptBody:string=''
  @State promptButton:string=''
  private decision?: (allowed:boolean)=>void = undefined
  private renderer:webview.WebviewController=new webview.WebviewController()
  private generation:number=0
  @State initialized:boolean=false
  private channel?:webview.WebMessagePort=undefined

  clearChannel():void {
    this.decide(false)
    try { this.channel?.close() } catch (_) {}
    this.channel=undefined
  }

  decide(allowed:boolean):void {
    const resolve=this.decision
    this.decision=undefined
    this.promptTitle=''
    this.promptBody=''
    this.promptButton=''
    if (resolve) resolve(allowed)
  }

  confirmRequest(title:string,body:string,button:string):Promise<boolean> {
    if (this.decision) return Promise.resolve(false)
    return new Promise<boolean>((resolve)=>{
      this.decision=resolve
      this.promptTitle=title
      this.promptBody=body
      this.promptButton=button
    })
  }

  async resource(raw:string,rev:number,channel:webview.WebMessagePort):Promise<void> {
    const current=():boolean=>this.allowRead && this.channel===channel && this.active && this.expanded &&
      !!this.itemId && this.generation===rev
    if (!current()) return
    if (raw==='closed') {
      this.clearChannel()
      this.allowRead=false
      return
    }
    if (raw.length>32768) return
    try {
      const event=JSON.parse(raw) as DocumentRequest
      if (!Number.isSafeInteger(event.seq)) return
      const host:DocumentHost={
        threadId:this.threadId,itemId:this.itemId,conversationThreadId:this.conversationThreadId,
        current:current,
        send:(method:string,body:Object)=>studioMcp(this.session,method,body,current),
        confirm:(title:string,body:string,button:string)=>this.confirmRequest(title,body,button)
      }
      const reply=await documentRequest(host,event)
      if (!current()) return
      const encoded=JSON.stringify(reply)
      channel.postMessageEvent(encoded.length>1048576?JSON.stringify({seq:event.seq,error:'返回内容超过大小限制'}):encoded)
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
      await this.renderer.runJavaScript('mountDocument.apply(null,'+args+'.concat(['+String(this.allowRead && !!this.itemId)+']))')
    } catch(e) {
      if (this.generation===rev) {
        this.clearChannel()
        this.allowRead=false
        this.message='无法验证此工具文档，原始输出仍可查看'
      }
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
          Button('允许读取资源').id('app-read-resources').fontSize(13).height(42).enabled(this.initialized && !this.loading)
            .onClick(()=> {
              this.allowRead=true
              this.start()
            })
        }
        Button('重新加载').id('app-reload').height(42).enabled(this.initialized && !this.loading)
          .onClick(()=>this.start())
      }.width('100%').height(60).padding(8).flexShrink(0)
      if (this.promptTitle) {
        Column({space:8}) {
          Text(this.promptTitle).fontSize(17).fontColor($r('app.color.ui_text'))
          Scroll() {
            Text(this.promptBody).fontSize(14).fontColor($r('app.color.ui_text')).width('100%')
          }.constraintSize({maxHeight:180})
          Row({space:12}) {
            Button('拒绝').onClick(()=>this.decide(false))
            Button(this.promptButton).onClick(()=>this.decide(true))
          }
        }.padding(10).width('100%')
      }
      if (this.loading) LoadingProgress().height(32).width(32)
      if (this.message) Text(this.message).fontColor($r('app.color.ui_muted'))
      Web({src:$rawfile('mcp-host.html'),controller:this.renderer})
        .javaScriptAccess(true).blockNetwork(true).fileAccess(false).domStorageAccess(false)
        .allowWindowOpenMethod(false).multiWindowAccess(false).geolocationAccess(false)
        .onPageEnd(()=>{ if (!this.initialized && this.expanded) {this.initialized=true;this.start()} })
        .width('100%').layoutWeight(1)
    }.expandSafeArea([SafeAreaType.SYSTEM],[SafeAreaEdge.BOTTOM]).backgroundColor($r('app.color.ui_canvas')).width('100%').height('100%')
  }
  build() {
    Button('打开工具 · '+this.app.tool).height(44).fontSize(14).id('app-tool-'+this.app.tool).enabled(this.active)
      .onClick(()=>{this.expanded=true})
      .bindContentCover($$this.expanded,this.fullscreen(),{modalTransition:ModalTransition.NONE,onDisappear:()=>this.invalidate()})
  }
}
