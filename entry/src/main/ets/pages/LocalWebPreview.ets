import { webview } from '@kit.ArkWeb'
import { Session } from '../Wire'
import { ViewerChoice, loopbackLink, pairedViewerOrigin } from './PreviewProtocol'
import { LocalWebTunnel } from './LocalWebTunnel'

export interface LocalWebControls {
  back:()=>void
  forward:()=>void
  reload:()=>void
  load:(url:string)=>void
}

// ProxyController affects all ArkWeb instances. Only the current preview may own it.
// A stale mount that finishes listening after a route change never installs its proxy.
let owner:LocalWebTunnel | undefined=undefined

@Component
export struct LocalWebPreview {
  @Prop session:Session
  @Prop address:string
  @Prop @Watch('changeServers') rows:ViewerChoice[]
  onNavigation:(url:string,back:boolean,forward:boolean,loading:boolean)=>void=()=>{}
  onFailure:(message:string)=>void=()=>{}
  bindControls:(controls?:LocalWebControls)=>void=()=>{}
  private controller:webview.WebviewController=new webview.WebviewController()
  private proxy?:LocalWebTunnel=undefined
  private ready:boolean=false
  private desired:string=''
  private loading:boolean=true

  private firstPage:boolean=true

  changeServers():void {
    this.proxy?.update(this.rows)
  }

  aboutToAppear():void {
    this.desired=this.address
  }

  aboutToDisappear():void {
    this.bindControls(undefined)
    this.shutdown()
  }

  private shutdown():void {
    const proxy=this.proxy
    this.proxy=undefined
    this.ready=false
    if (!proxy) return
    try { this.controller.stop() } catch (_) {}
    proxy.close()
    if (proxy===owner) {
      owner=undefined
      try { webview.ProxyController.removeProxyOverride(()=>{}) } catch (_) {}
    }
  }

  private allowed(url:string):boolean {
    const link=loopbackLink(url)
    return !!link && this.rows.some((choice:ViewerChoice)=>loopbackLink(choice.address)?.port===link.port)
  }

  private fail(message:string):void {
    if (!this.proxy) return
    this.shutdown()
    this.onFailure(message)
  }

  private navigate(url:string):void {
    if (!this.allowed(url)) { this.fail('请选择当前 Studio 已报告的本地服务'); return }
    this.desired=url
    if (!this.ready) return
    try { this.controller.loadUrl(url) } catch (_) { this.fail('无法打开本地网页') }
  }

  private async start():Promise<void> {
    if (owner || !pairedViewerOrigin(this.session.origin) || !this.allowed(this.desired)) {
      this.onFailure('无法独立打开此 Studio 的本地预览')
      return
    }
    const proxy=new LocalWebTunnel()
    this.proxy=proxy
    owner=proxy
    this.bindControls({
      back:()=>{ if(this.ready && this.controller.accessBackward()) this.controller.backward() },
      forward:()=>{ if(this.ready && this.controller.accessForward()) this.controller.forward() },
      reload:()=>{ if(this.ready) this.controller.refresh() },
      load:(url:string)=>this.navigate(url)
    })
    try {
      const port=await proxy.start(this.session,this.rows,()=>this.fail('本地预览代理已断开'))
      if (this.proxy!==proxy) return
      const rules=new webview.ProxyConfig()
      rules.clearImplicitRules()
      rules.insertProxyRule('socks://127.0.0.1:'+port)
      webview.ProxyController.applyProxyOverride(rules,()=>{
        if (this.proxy!==proxy) return
        this.ready=true
        this.navigate(this.desired)
      })
    } catch (_) { this.fail('无法启用本地预览代理') }
  }

  private report(url:string,loading:boolean):void {
    if (!this.ready || !this.allowed(url)) return
    if (this.firstPage && !loading) {
      this.firstPage=false
      this.controller.clearHistory()
    }
    this.loading=loading
    this.onNavigation(url,this.controller.accessBackward(),this.controller.accessForward(),loading)
  }

  build() {
    Web({src:'about:blank',controller:this.controller,incognitoMode:true})
      .width('100%').height('100%')
      .fileAccess(false).javaScriptAccess(true).domStorageAccess(true)
      .multiWindowAccess(false).allowWindowOpenMethod(false)
      .onControllerAttached(()=>{ this.start() })
      .onLoadIntercept((event)=>{
        if (!event) return true
        const url=event.data.getRequestUrl()
        return url!=='about:blank' && (!this.ready || !this.allowed(url))
      })
      .onPageBegin((event)=>{ if (event) this.report(event.url,true) })
      .onNavigationEntryCommitted((entry)=>{
        if (entry.isMainFrame) this.report(entry.url,this.loading)
      })
      .onPageEnd((event)=>{ if (event) this.report(event.url,false) })
      .onErrorReceive((event)=>{
        if (event && event.request.isMainFrame() && event.request.getRequestUrl()!=='about:blank' &&
          event.error.getErrorCode()!==-3) this.fail('本地网页加载失败，请检查服务、证书和 Studio 隧道权限')
      })
  }
}
