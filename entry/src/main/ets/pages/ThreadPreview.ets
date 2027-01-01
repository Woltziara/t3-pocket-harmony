import { common } from '@kit.AbilityKit'
import { LocalWebPreview, LocalWebControls } from './LocalWebPreview'
import { DeviceStream } from './DeviceStream'
import { PreviewExport } from './PreviewExport'
import { PreviewDownload, previewDownloadNotice } from './PreviewProtocol'
import { image } from '@kit.ImageKit'
import { Session } from '../Wire'
import { studioRead, subscribe } from '../Studio'
import { BookBlock } from '../BookPreview'
import { PreviewTransport, ViewerEvents } from './ThreadPreviewTransport'
import { supportsViewer, pairedViewerOrigin, viewerBrowserTabs, selectViewer, viewerDevices, viewerServers,
  remoteAddress, loopbackLink, viewerControl, viewerPointer, BrowserSnapshot, DeviceSnapshot, ServerSnapshot,
  PreviewQuery, PreviewSettings, ViewerChoice, ViewerMessage } from './PreviewProtocol'

const canvasColor=$r('app.color.ui_canvas')
const textColor=$r('app.color.ui_text')
const actionColor=$r('app.color.ui_accent')
const subdued=$r('app.color.ui_muted')
const fieldColor=$r('app.color.ui_fill')
const highlighted=$r('app.color.ui_selected')

@Component
export struct ThreadPreview {
  @Prop @Watch('restart') session:Session
  @Prop @Watch('restart') mode:string
  @Prop @Watch('restart') threadId:string
  @Prop @Watch('restart') active:boolean=true
  @Prop initialTab:string=''
  @Prop initialUrl:string=''
  @Prop inPanel:boolean=false
  @Prop expandable:boolean=false
  resize:()=>void=()=>{}
  @State localBack:boolean=false
  @State localForward:boolean=false
  @State localLoading:boolean=false
  @State saving:boolean=false
  @State offered?:PreviewDownload=undefined
  private web?:LocalWebControls=undefined
  private transfer?:PreviewExport=undefined
  private pendingTab:string=''
  private seen:string[]=[]

  onExit:()=>void = () => {}
  backHandler:(handler?:()=>void)=>void = () => {}
  @State rows:ViewerChoice[]=[]
  @State current:string=''
  @State address:string=''
  @State entry:string=''
  @State hasInput:boolean=false
  @State panel:boolean=false
  @State blocked:boolean=false
  @State status:string=''
  @State error:string=''
  @State notice:string=''
  @State image?:image.PixelMap=undefined
  @State rotation:number=0
  @State frameWidth:number=1
  @State frameHeight:number=1
  @State viewportWidth:number=0
  @State viewportHeight:number=0
  @State control:string=''
  @State interactive:boolean=false
  @State html:BookBlock[]=[]
  @State previous:string[]=[]
  @State live:boolean=false
  @State retries:number=0
  private dispose?:()=>void=undefined
  private channel?:PreviewTransport=undefined
  private alive:boolean=false
  private generation:number=0
  private linkRevision:number=0
  private listRequest:number=0
  private listTimer:number=-1
  private reconnectTimer:number=-1
  private viewScroll:Scroller=new Scroller()
  private bound:string=''
  private accepted:boolean=false

  aboutToAppear():void {
    this.alive=true
    this.backHandler(() => this.back())
    this.restart()
  }
  aboutToDisappear():void {
    this.alive=false
    this.backHandler(undefined)
    this.disconnect()
  }
  private disconnect():void {
    this.generation++
    this.listRequest++
    clearTimeout(this.listTimer)
    this.dispose?.()
    this.dispose=undefined
    this.stopViewer()
  }
  private stopViewer():void {
    this.linkRevision++
    this.cancelSave()
    this.web=undefined
    this.localBack=false; this.localForward=false; this.localLoading=false
    clearTimeout(this.reconnectTimer)
    this.channel?.close()
    this.channel=undefined
    const old=this.image
    this.image=undefined
    old?.release().catch(()=>{})
    this.html=[]
    this.viewportWidth=0
    this.viewportHeight=0
    this.control=''
    this.interactive=false
    this.live=false
  }
  exit():void {
    this.disconnect()
    this.onExit()
  }
  back():void {
    if (this.offered || this.saving) { this.cancelSave();return }
    if (this.panel) { this.panel=false; return }
    if (this.mode==='local' && this.localBack && this.web) { this.web.back();return }
    this.exit()
  }
  restart():void {
    this.disconnect()
    if (!this.alive || !this.active) return
    const identity=JSON.stringify([this.session.workspaceKey,this.session.environmentId,this.threadId,this.mode])
    if (this.bound!==identity) {
      this.bound=identity
      this.seen=[];this.pendingTab=''
      this.current=this.initialTab
      this.previous=[]
      this.address=''
      this.entry=this.mode==='local' ? loopbackLink(this.initialUrl)?.url || '' : ''
      this.hasInput=false
      this.rotation=0
    }
    this.retries=0
    this.panel=false
    this.rows=[]
    this.error=''; this.notice=''; this.blocked=false
    this.prepare()
  }

  async prepare():Promise<void> {
    const token=this.generation
    try {
      this.status='正在读取 Studio 预览权限…'
      if (!this.threadId || !pairedViewerOrigin(this.session.origin)) throw new Error('当前会话连接不可用')
      const none:PreviewQuery={}
      const config=await studioRead(this.session,'server.getConfig',none) as PreviewSettings
      if (token!==this.generation) return
      if (!supportsViewer(config,this.session.environmentId || '',this.mode)) {
        this.blocked=true
        this.status=this.mode==='device' ? 'Studio 未启用设备支持' :
          this.mode==='local' ? '本地预览隧道已关闭或受管理策略限制' : '当前 Studio 不支持远程浏览器'
        return
      }
      this.status='正在读取预览列表…'
      // Preview events emit changes only. A quiet tab never satisfies Studio.subscribe's initial-snapshot timeout.
      if (this.mode==='browser') { this.listSoon(0); return }
      const tag=this.mode==='device'?'subscribeDeviceState':'subscribeDiscoveredLocalServers'
      this.dispose=subscribe(this.session,tag,none,(value:Object) => {
        if (token!==this.generation) return
        try {
          if(this.mode==='device') this.update(viewerDevices(value as DeviceSnapshot,this.threadId))
          else if (this.mode==='local') this.update(viewerServers(value as ServerSnapshot,this.threadId))
        } catch (_) { this.failList('无法识别预览列表，请重试') }
      },() => {
        if (token===this.generation) this.failList('Studio 预览列表断开，请重新连接')
      })
    } catch (_) {
      if (token===this.generation) this.failList('无法读取环境设置，请检查 Studio 状态与权限')
    }
  }

  failList(error:string):void {
    this.disconnect()
    this.rows=[]
    this.status=''
    this.error=error
  }
  listSoon(delay:number):void {
    clearTimeout(this.listTimer)
    this.listTimer=setTimeout(() => this.readTabs(),delay)
  }
  async readTabs():Promise<void> {
    const token=++this.listRequest
    const query:PreviewQuery={threadId:this.threadId}
    try {
      const snapshot=await studioRead(this.session,'preview.list',query) as BrowserSnapshot
      if (token!==this.listRequest) return
      this.update(viewerBrowserTabs(snapshot,this.threadId))
      if (token===this.listRequest && this.rows.length) this.listSoon(3500)
    } catch (_) { if (token===this.listRequest) this.failList('Studio 未返回网页标签，请检查浏览器支持或连接') }
  }

  update(rows:ViewerChoice[]):void {
    this.rows=rows
    if (!rows.length) {
      if (this.mode!=='local') { this.exit(); return }
      this.stopViewer()
      this.address=''
      this.entry=''
      this.status='Studio 暂未发现可读取的本地网页'
      return
    }
    if (this.mode==='local') {
      if (!this.address) {
        if (this.entry && loopbackLink(this.entry) && this.rows.some((r:ViewerChoice) => loopbackLink(r.address)?.port===loopbackLink(this.entry)?.port)) { this.openPage(this.entry);return }
        this.status='选择 Studio 服务后打开'
        if (!this.entry) this.entry=rows[0].address
      } else {
        const previous=loopbackLink(this.address)
        if (!previous || !rows.some((item:ViewerChoice) => loopbackLink(item.address)?.port===previous.port)) {
          this.stopViewer(); this.address=''; this.error='服务已从 Studio 列表移除，请选择其他服务'
        }
      }
      return
    }
    if (this.mode==='device') {
      const picked=selectViewer(rows,this.current)
      if (picked) { this.current=picked.key; this.status='' }
      return
    }
    if (this.pendingTab && rows.some((row:ViewerChoice) => row.key===this.pendingTab)) {
      this.current=this.pendingTab
      this.pendingTab=''
    }
    const next=selectViewer(rows,this.current)
    if (!next) return
    if (!this.channel || this.current!==next.key) this.choose(next)
    else if (next.address!==this.address) {
      this.address=next.address
      if (!this.hasInput) this.entry=next.address
    }
  }

  chosen():ViewerChoice | undefined {
    return this.rows.find((choice:ViewerChoice)=>choice.key===this.current)
  }

  choose(choice:ViewerChoice):void {
    if (!this.rows.some((item:ViewerChoice)=>item.key===choice.key)) return
    this.panel=false
    this.pendingTab=''
    this.stopViewer()
    this.pendingTab=''
    this.current=choice.key
    this.address=choice.address
    this.entry=choice.address
    this.hasInput=false
    this.rotation=0
    this.retries=0
    this.notice=''
    if (this.mode!=='device') this.startViewer(choice)
  }

  transport(token:number):PreviewTransport {
    const events:ViewerEvents={
      frame:(picture:image.PixelMap) => {
        if (token!==this.linkRevision) { picture.release().catch(()=>{}); return }
        const old=this.image
        this.image=picture
        old?.release().catch(()=>{})
        this.live=true
        this.error=''
        this.status=''
        this.retries=0
      },
      text:(raw:string) => {
        if (token!==this.linkRevision) return
        const offer=previewDownloadNotice(raw)
        if (offer && this.mode==='browser' && !this.saving && !this.offered) {
          const key=JSON.stringify([this.current,offer.id])
          if (!this.seen.includes(key)) {
            this.seen=this.seen.slice(-63).concat([key])
            this.offered=offer
          }
          return
        }
        const event=viewerControl(raw)
        if (event?.type==='popup' && event.tabId && this.mode==='browser') {
          this.pendingTab=event.tabId
          this.listSoon(0)
          return
        }
        if (event?.type==='control') {
          this.interactive=event.canOperate===true
          this.control=event.controller || ''
        } else if (event?.type==='viewport') {
          this.viewportWidth=event.width || 0
          this.viewportHeight=event.height || 0
        }
      },
      content:(blocks:BookBlock[]) => {
        if (token!==this.linkRevision) return
        this.status='本地网页正文 · 已停用脚本、外链和子资源'
        this.html=blocks; this.live=true
        this.viewScroll.scrollTo({xOffset:0,yOffset:0})
      },
      failed:(reason:string) => {
        if (token!==this.linkRevision) return
        this.live=false
        this.interactive=false
        this.control=''
        this.status=''
        this.error=reason
        if (this.mode==='local' || this.retries>=3) return
        const delay=750*Math.pow(2,this.retries++)
        this.status='正在重连 · 第 '+this.retries+' 次'
        this.reconnectTimer=setTimeout(() => {
          if (token!==this.linkRevision || !this.active) return
          const row=this.chosen()
          if (row) this.startViewer(row)
        },delay)
      }
    }
    return new PreviewTransport(this.session,this.threadId,events)
  }

  startViewer(choice:ViewerChoice):void {
    if (!this.active || !this.alive) return
    this.cancelSave()
    this.channel?.close()
    this.interactive=false
    this.control=''
    this.viewportWidth=0; this.viewportHeight=0
    this.status='连接画面…'
    this.error=''
    this.channel=this.transport(++this.linkRevision)
    this.channel.connect(choice)
  }

  openPage(value:string,back:boolean=false):void {
    const target=loopbackLink(value)
    if (!target || !this.rows.some((item:ViewerChoice) => loopbackLink(item.address)?.port===target.port)) {
      this.notice='请使用 Studio 列出的 localhost 或 127.0.0.1 的 HTTP 或 HTTPS 地址'
      return
    }
    this.current=this.rows.find((item:ViewerChoice) => loopbackLink(item.address)?.port===target.port)?.key || ''
    this.panel=false
    const reload=this.address===target.url
    this.address=target.url
    this.entry=target.url
    this.hasInput=false
    this.notice='';this.error=''
    this.status='正在打开本地页面…'
    this.live=true
    if (reload) this.web?.reload()
    else this.web?.load(target.url)
  }

  cancelSave():void {
    this.transfer?.cancel()
    this.transfer=undefined
    this.offered=undefined
    this.saving=false
  }

  async saveOffer():Promise<void> {
    const item=this.offered
    const tab=this.chosen()?.tabId
    if (this.saving || !this.active || !this.alive || !item || !tab || this.mode!=='browser') return
    const job=new PreviewExport()
    this.transfer=job
    this.saving=true
    try {
      const saved=await job.save(this.getUIContext().getHostContext() as common.UIAbilityContext,this.session,this.threadId,tab,item)
      if (this.transfer===job) this.notice=saved?'已保存 '+item.fileName:'已取消保存'
    } catch (_) {
      if (this.transfer===job) this.notice='无法保存下载，请确认连接或重新下载'
    } finally {
      if (this.transfer===job) this.cancelSave()
    }
  }

  @Builder
  downloadPanel() {
    Column({space:8}) {
      Text('下载完成 · '+this.offered?.fileName).fontColor(textColor).maxLines(2).fontSize(16).width('100%')
      Text(String(this.offered?.sizeBytes || 0)+' 字节').fontColor(subdued).fontSize(13).width('100%')
      Row({space:8}) {
        this.icon('dismiss-download','暂不保存','暂不保存',() => this.cancelSave())
        Button(this.saving?'正在保存…':'另存为').enabled(!this.saving).id('viewer-save-download')
          .onClick(() => { this.saveOffer() })
      }
    }.padding(12).backgroundColor(fieldColor).borderRadius(12).width('100%')
  }

  ownsControl():boolean {
    return this.mode==='browser' && this.live && this.interactive && this.control==='you'
  }
  send(input:ViewerMessage):void {
    if (!this.ownsControl()) return
    this.notice=''
    this.channel?.send(input)
    if (input.type==='history' || input.type==='reload' || input.type==='navigate') this.listSoon(300)
  }
  navigate():void {
    if (this.mode==='local') { this.openPage(this.entry); return }
    if (this.entry && this.entry===this.address) {
      this.hasInput=false
      this.send({type:'reload'})
      return
    }
    const url=remoteAddress(this.entry)
    if (!url) { this.notice='请使用有效的 HTTP 或 HTTPS 地址'; return }
    this.hasInput=false
    this.send({type:'navigate',url:url})
  }
  touch(x:number,y:number):void {
    if (!this.ownsControl()) return
    const commands=viewerPointer(x,y,this.frameWidth,this.frameHeight,this.viewportWidth,this.viewportHeight)
    for (const cmd of commands) this.send(cmd)
  }

  @Builder
  icon(key:string,symbol:string,description:string,invoke:()=>void) {
    Button(symbol,{type:ButtonType.Normal}).height(44).constraintSize({minWidth:44}).padding({left:8,right:8})
      .fontColor(actionColor).backgroundColor(fieldColor).borderRadius(13).fontSize(16)
      .id('viewer-'+key).accessibilityText(description).onClick(() => invoke())
  }

  @Builder
  navigation() {
    Row({space:6}) {
      Button('‹',{type:ButtonType.Normal}).height(44).constraintSize({minWidth:44}).padding({left:8,right:8})
        .fontColor(actionColor).backgroundColor(fieldColor).borderRadius(13).fontSize(16)
        .id('viewer-back').accessibilityText('上一页')
        .enabled(this.mode==='local'?this.localBack:this.ownsControl() && this.chosen()?.back===true)
        .onClick(() => {
          if (this.mode==='local') this.web?.back()
          else this.send({type:'history',delta:-1})
        })
      if (this.mode==='local' && this.localForward) {
        this.icon('forward','›','下一页',() => { this.web?.forward() })
      }
      TextInput({text:this.entry,placeholder:this.mode==='local'?'http://localhost:端口':'输入网页地址'})
        .height(46).layoutWeight(1).backgroundColor(fieldColor).fontColor(textColor).maxLength(4096)
        .enabled(!this.blocked && (this.mode==='local' || this.ownsControl()))
        .onChange((text:string) => { this.entry=text; this.hasInput=text!==this.address; this.notice='' })
        .onSubmit(() => { this.navigate() })
      Button(this.hasInput || !this.address?'打开':'↻',{type:ButtonType.Normal}).height(44).constraintSize({minWidth:44}).padding({left:8,right:8})
        .fontColor(actionColor).backgroundColor(fieldColor).borderRadius(13).fontSize(16)
        .id('viewer-reload').accessibilityText(this.hasInput || !this.address?'打开网页':'刷新页面')
        .enabled(!!this.rows.length && (this.mode==='local'||this.ownsControl()))
        .onClick(() => {
          if (this.hasInput || !this.address || this.mode==='local') this.navigate()
          else this.send({type:'reload'})
        })
    }.width('100%')
    if (this.mode==='browser' && this.live) {
      Row({space:6}) {
        Text(this.control==='you'?'可操作':this.control==='agent'?'助手正在操作':this.control==='another-viewer'?
          '另一位查看者正在操作':'正在观看').fontSize(14).fontColor(subdued).layoutWeight(1)
        if (this.ownsControl()) {
          this.icon('release','交回','交回控制权',() => { this.send({type:'releaseControl'}) })
        } else if (this.interactive) {
          this.icon('take','接管','接管当前标签',() => { this.channel?.send({type:'takeControl'}) })
        }
      }.width('100%')
    }
  }

  @Builder
  selection() {
    List({space:6}) {
      ForEach(this.rows,(row:ViewerChoice) => {
        ListItem() {
          Column({space:4}) {
            Text((this.current===row.key?'✓  ':'')+row.title).fontColor(textColor).fontSize(16).maxLines(2)
            if (row.address) { Text(row.address).fontSize(13).fontColor(subdued).maxLines(2) }
          }.width('100%').alignItems(HorizontalAlign.Start).padding(12).borderRadius(12)
            .backgroundColor(this.current===row.key?highlighted:fieldColor)
            .onClick(() => {
              if (this.mode==='local') this.openPage(row.address)
              else if (this.current===row.key) this.panel=false
              else this.choose(row)
            })
        }
      },(row:ViewerChoice)=>JSON.stringify([row.key,row.title,row.address,this.current===row.key]))
    }.width('100%').layoutWeight(1)
  }

  build() {
    Column({space:8}) {
      Row({space:6}) {
        this.icon('exit','×','关闭预览',() => { this.exit() })
        Text(this.mode==='device'?'设备预览':this.mode==='local'?'本地预览':'浏览器预览').fontColor(textColor)
          .fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
        if (this.expandable) {
          if (this.inPanel) {
            this.icon('expand','⛶','全屏预览',() => this.resize())
          } else {
            this.icon('expand','◫','返回检查器',() => this.resize())
          }
        }
        if (this.rows.length) {
          Button(this.panel?'收起':(this.mode==='device'?'设备':this.mode==='local'?'服务':'标签')+' '+this.rows.length,
            {type:ButtonType.Normal}).height(44).constraintSize({minWidth:44}).padding({left:8,right:8})
            .fontColor(actionColor).backgroundColor(fieldColor).borderRadius(13).fontSize(16)
            .id('viewer-select').accessibilityText('选择预览').onClick(() => { this.panel=!this.panel })
        }
      }.width('100%')
      if (this.mode!=='device' && !this.blocked) { this.navigation() }
      if (this.status) { Text(this.status).fontColor(subdued).fontSize(14).width('100%') }
      if (this.notice || this.error) {
        Text(this.notice || this.error).fontSize(14).fontColor(subdued).width('100%')
      }
      if (this.error || this.blocked || (!this.rows.length && !this.busyState())) {
        Button('刷新连接').height(44).onClick(() => { this.restart() })
      }
      if (this.offered) { this.downloadPanel() }
      if (this.mode==='local' && this.address && this.active && !this.blocked && this.rows.length>0) {
        LocalWebPreview({session:this.session,address:this.address,rows:this.rows,
          bindControls:(actions?:LocalWebControls) => {this.web=actions},
          onFailure:(message:string) => { this.status='';this.error=message },
          onNavigation:(url:string,back:boolean,forward:boolean,loading:boolean) => {
            if (!this.alive || !this.active || this.mode!=='local') return
            this.localBack=back;this.localForward=forward;this.localLoading=loading
            this.status=loading?'正在加载页面…':''
            if (url && url!=='about:blank') {
              this.address=url
              if (!this.hasInput) this.entry=url
            }
          }
        }).width('100%').layoutWeight(1).visibility(this.panel?Visibility.None:Visibility.Visible)
      }
      if (this.panel || (this.mode==='local' && !this.address && this.rows.length>0)) {
        this.selection()
      } else if (this.mode==='device' && this.chosen() && this.active && !this.blocked) {
        DeviceStream({session:this.session,threadId:this.threadId,choice:this.chosen()!}).width('100%').layoutWeight(1)
      } else if (this.mode==='browser') {
        Stack() {
          if (this.image) {
            Image(this.image).objectFit(ImageFit.Contain).width('100%').height('100%').id('thread-preview-frame')
              .rotate({angle:this.rotation}).opacity(this.live?1:0.45)
              .onClick((event:ClickEvent) => this.touch(event.x,event.y))
              .gesture(PanGesture({direction:PanDirection.Vertical}).onActionEnd((event:GestureEvent) => {
                if (this.ownsControl() && Math.abs(event.offsetY)>8) {
                  this.send({type:'wheel',x:Math.floor(this.viewportWidth/2),y:Math.floor(this.viewportHeight/2),
                    deltaX:0,deltaY:Math.round(-event.offsetY),modifiers:0})
                }
              }))
          } else if (this.busyState()) {
            LoadingProgress().width(36).height(36)
          }
        }.onAreaChange((before:Area,area:Area) => {
          this.frameWidth=Number(area.width); this.frameHeight=Number(area.height)
        }).width('100%').layoutWeight(1).clip(true).backgroundColor(fieldColor)
      }
    }.width('100%').height('100%').padding(12).backgroundColor(canvasColor)
  }
  busyState():boolean {
    return this.active && !this.error && !this.blocked && !this.live && this.status.includes('…')
  }
}
