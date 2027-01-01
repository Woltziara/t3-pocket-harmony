import { preferences } from '@kit.ArkData'
import { webview } from '@kit.ArkWeb'
import { Session, Thread } from '../Wire'
import { subscribe, sessionPermissions, terminalWrite, taskWrite } from '../Studio'

interface TerminalShortcut { label:string; data:string }
const DEFAULT_TERMINAL_FONT_SIZE = 10.5
const TERMINAL_FONT_SIZE_STEP = 0.5
const MIN_TERMINAL_FONT_SIZE = 6
const MAX_TERMINAL_FONT_SIZE = 14

interface TerminalTarget {
  threadId: string; terminalId: string; cwd: string; worktreePath: string | null
  cols: number; rows: number; maxHistoryBytes: number
}
interface TerminalSnapshot {
  threadId: string; terminalId: string; status: string; history: string
  pid?: number; cols?: number; rows?: number; sequence?: number
}
interface TerminalEvent {
  type: string; threadId?: string; terminalId?: string; snapshot?: TerminalSnapshot
  data?: string; sequence?: number; cols?: number; rows?: number
}

interface TerminalKey { threadId: string; terminalId: string }
interface TerminalClose extends TerminalKey { deleteHistory:boolean }
interface TerminalObserve extends TerminalKey { maxHistoryBytes: number }
interface TerminalSummary extends TerminalKey { status: string }
interface TerminalChange extends TerminalKey { type:string; terminals?:TerminalSummary[]; terminal?:TerminalSummary }
interface TerminalQuery {}

@Component
export struct Terminal {
  @Prop session: Session
  @Prop thread: Thread
  @Prop root: string
  onExit: () => void = () => {}
  onPair: () => void = () => {}
  @State status: string = '检查终端权限…'
  @State denied: boolean = false
  @State input: string = ''
  @State writing: boolean = false
  @State pid: number = 0
  @State ready: boolean = false
  private controller: webview.WebviewController = new webview.WebviewController()
  private unsubscribe?: () => void
  private generation: number = 0
  private sequence: number = -1
  @State terminalId: string = ''
  @State tabs: string[] = []
  @State operate: boolean = false
  private stopMeta?: () => void
  private tabDrafts: Map<string,string> = new Map()
  private revision: number = 0
  @State font: number = DEFAULT_TERMINAL_FONT_SIZE
  private shortcuts: TerminalShortcut[] = [
    {label:'↑',data:'\u001b[A'}, {label:'↓',data:'\u001b[B'}, {label:'←',data:'\u001b[D'},
    {label:'→',data:'\u001b[C'}, {label:'esc',data:'\u001b'}, {label:'tab',data:'\t'},
    {label:'~',data:'~'}, {label:'|',data:'|'}, {label:'/',data:'/'}, {label:'-',data:'-'}
  ]
  private cols: number = 0
  private rows: number = 0

  aboutToAppear(): void {
    try {
      const store = preferences.getPreferencesSync(this.getUIContext().getHostContext()!,{name:'terminal-ui'})
      const saved = Number(store.getSync('font',DEFAULT_TERMINAL_FONT_SIZE))
      if (Number.isFinite(saved)) this.font = Math.max(MIN_TERMINAL_FONT_SIZE,Math.min(MAX_TERMINAL_FONT_SIZE,saved))
    } catch (_) { this.font = DEFAULT_TERMINAL_FONT_SIZE }
  }

  applyFont(): void {
    this.controller.runJavaScript('window.terminalFont(' + this.font + ')').catch(() => {
      this.status = '终端字号调整失败'
    })
  }

  async changeFont(delta:number): Promise<void> {
    this.font = Math.max(MIN_TERMINAL_FONT_SIZE,Math.min(MAX_TERMINAL_FONT_SIZE,this.font + delta))
    this.applyFont()
    try {
      const store = preferences.getPreferencesSync(this.getUIContext().getHostContext()!,{name:'terminal-ui'})
      store.putSync('font',this.font)
      await store.flush()
    } catch (_) { this.status = '字号仅对本次生效' }
  }

  sendKey(data:string): void {
    this.write(data,false)
  }

  async clearOutput(): Promise<void> {
    if (!this.operate || !this.pid || this.writing || !this.terminalId) return
    const version = this.generation
    this.writing = true
    try {
      const key:TerminalKey = {threadId:this.thread.id,terminalId:this.terminalId}
      await taskWrite(this.session,'terminal.clear',key)
    } catch (_) {
      if (version === this.generation) this.status = '清屏失败，请检查连接与权限'
    } finally { this.writing = false }
  }

  aboutToDisappear(): void {
    this.revision++
    this.stopMeta?.()
    this.detach()
  }

  updateTabs(change: TerminalChange): void {
    const threadId = this.thread.id
    if (change.type === 'snapshot') {
      const list = (change.terminals || []).filter((item:TerminalSummary) => item.threadId === threadId)
      this.tabs = list.map((r:TerminalSummary) => r.terminalId).sort((a:string,b:string) => a.localeCompare(b))
      if (!this.terminalId) {
        const running = list.filter((item:TerminalSummary) => ['starting','running'].includes(item.status))
        const row = running.find((item:TerminalSummary) => item.terminalId === 'term-1') || running[0]
        const id = row?.terminalId || (this.operate ? 'term-1' : this.tabs[0])
        if (id) this.attach(id)
        else this.status = '此会话暂无可查看的终端'
      }
    } else if (change.type === 'upsert' && change.terminal?.threadId === threadId) {
      const id = change.terminal.terminalId
      if (!this.tabs.includes(id)) this.tabs = this.tabs.concat(id)
      if (!this.terminalId) this.attach(id)
    } else if (change.type === 'remove' && change.threadId === threadId) {
      this.tabs = this.tabs.filter((id:string) => id !== change.terminalId)
      if (change.terminalId === this.terminalId) {
        this.detach()
        this.terminalId = ''
        this.status = '终端已关闭'
      }
    }
  }

  newTab(): void {
    if (!this.operate || this.writing) return
    let n = 1
    while (this.tabs.concat(this.terminalId).some((id:string) => id.split('-')[1] === String(n))) n++
    this.attach('term-' + n)
  }

  confirmEnd(): void {
    const id = this.terminalId
    const revision = this.revision
    if (!id || !this.operate || this.writing) return
    this.getUIContext().showAlertDialog({
      title:'关闭终端 ' + id + '？', message:'这会停止此终端中的进程并删除终端历史。',
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'确认关闭',action:async () => {
        if (id !== this.terminalId || revision !== this.revision || this.writing) return
        this.writing = true
        try {
          const payload: TerminalClose = {threadId:this.thread.id,terminalId:id,deleteHistory:true}
          await taskWrite(this.session,'terminal.close',payload)
          if (this.revision === revision) this.onExit()
        } catch (e) {
          if (this.revision === revision) this.status = '关闭未确认，请先检查连接及终端状态'
        } finally { this.writing = false }
      }}
    })
  }

  detach(): void {
    this.generation++
    this.unsubscribe?.()
    this.unsubscribe = undefined
    this.pid = 0
  }

  async connect(): Promise<void> {
    this.detach()
    const revision = ++this.revision
    this.stopMeta?.()
    this.status = '检查终端权限…'
    this.denied = false
    this.operate = false
    try {
      const scopes = await sessionPermissions(this.session)
      if (revision !== this.revision) return
      this.operate = scopes.includes('terminal:operate')
      if (!this.operate && !scopes.includes('terminal:read')) {
        this.denied = true
        this.status = '当前连接无法查看终端'
        return
      }
      this.status = '正在读取终端列表…'
      this.stopMeta = subscribe(this.session,'subscribeTerminalMetadata',{} as TerminalQuery,(value:Object) => {
        if (revision === this.revision) this.updateTabs(value as TerminalChange)
      },() => {
        if (revision !== this.revision || this.terminalId) return
        if (this.operate) this.attach('term-1')
        else this.status = '无法读取终端列表，请重连'
      })
      if (this.terminalId) this.attach(this.terminalId)
    } catch (e) {
      if (revision === this.revision) this.status = '暂时无法核对终端权限'
    }
  }

  attach(id: string): void {
    if (this.writing || !id) return
    if (this.terminalId) this.tabDrafts.set(this.terminalId,this.input)
    this.detach()
    this.terminalId = id
    this.input = this.tabDrafts.get(id) || ''
    this.draw(true,'')
    const generation = this.generation
    try {
      this.status = '正在连接 Studio 终端…'
      this.sequence = -1
      const target: TerminalTarget = {
        threadId:this.thread.id,terminalId:this.terminalId,cwd:this.thread.worktreePath || this.root,
        worktreePath:this.thread.worktreePath || null,cols:this.cols,rows:this.rows,maxHistoryBytes:262144
      }
      const observer:TerminalObserve = {threadId:this.thread.id,terminalId:id,maxHistoryBytes:262144}
      this.unsubscribe = subscribe(this.session,this.operate ? 'terminal.attach' : 'terminal.observe',this.operate ? target : observer,(value: Object) => {
        if (generation === this.generation) this.receive(value as TerminalEvent)
      },() => {
        if (generation !== this.generation) return
        this.pid = 0
        this.status = '终端已断开，请重新连接'
      })
    } catch (e) {
      if (generation === this.generation) this.status = (e as Error).message
    }
  }

  receive(event: TerminalEvent): void {
    const snapshot = event.snapshot
    if (snapshot) {
      if (snapshot.threadId !== this.thread.id || snapshot.terminalId !== this.terminalId) return
      this.sequence = snapshot.sequence ?? -1
      this.pid = snapshot.status === 'running' ? snapshot.pid || 0 : 0
      this.status = this.pid ? (this.operate ? '已连接' : '只读观察') : snapshot.status === 'starting' ? '启动中…' : '终端已退出'
      this.draw(true,snapshot.history,snapshot.cols,snapshot.rows)
      return
    }
    if (event.threadId !== this.thread.id || event.terminalId !== this.terminalId) return
    if (event.sequence !== undefined && event.sequence <= this.sequence) return
    this.sequence = event.sequence ?? this.sequence
    if (event.type === 'output' || event.type === 'cleared' || event.type === 'activity') {
      this.draw(event.type === 'cleared',event.data || '',event.cols,event.rows)
    } else if (['exited','closed','error'].includes(event.type)) {
      this.pid = 0
      this.status = event.type === 'error' ? '终端运行出错' : '终端已退出'
    }
  }

  draw(reset: boolean, data: string, cols?: number, rows?: number): void {
    const generation = this.generation
    const argument = JSON.stringify(data).replace(/\u2028/g,'\\u2028').replace(/\u2029/g,'\\u2029')
    const script = 'window.drawTerminal(' + (reset ? 'true' : 'false') + ',' + argument + ',' +
      (cols || 0) + ',' + (rows || 0) + ')'
    this.controller.runJavaScript(script).catch(() => {
      if (generation !== this.generation) return
      this.detach()
      this.status = '终端显示中断，请重新连接'
    })
  }

  async write(data: string,clear: boolean): Promise<void> {
    if (!this.operate || !this.pid || this.writing || !data) return
    const generation = this.generation
    this.writing = true
    try {
      await terminalWrite(this.session,this.thread.id,this.terminalId,data,this.pid)
      if (generation === this.generation && clear) this.input = ''
    } catch (e) {
      if (generation === this.generation) {
        this.detach()
        this.status = '终端输入未确认，请重连查看输出'
      }
    } finally { this.writing = false }
  }

  build() {
    Column({space:8}) {
      Row({space:8}) {
        Button('返回').height(38).backgroundColor(Color.Transparent).fontColor($r('app.color.ui_text'))
          .onClick(() => this.onExit())
        Text('终端 · ' + this.thread.title).fontSize(16).fontColor($r('app.color.ui_text'))
          .fontWeight(FontWeight.Medium).maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
        if (!this.denied && !this.pid) {
          Button('重连').height(36).enabled(this.ready && !this.writing).onClick(() => this.connect())
        }
      }.width('100%')
      if (!this.denied) {
        Scroll() {
          Row({space:6}) {
            ForEach(this.tabs,(id:string) => {
              Button(id).height(40).id('terminal-tab-' + id).enabled(!this.writing && this.terminalId !== id)
                .onClick(() => this.attach(id))
            },(id:string) => id)
            Button('A−').enabled(this.ready && this.font > MIN_TERMINAL_FONT_SIZE).accessibilityText('减小终端字号')
              .onClick(() => this.changeFont(-TERMINAL_FONT_SIZE_STEP))
            Text(String(this.font)).fontSize(12).fontColor($r('app.color.ui_text'))
            Button('A+').enabled(this.ready && this.font < MAX_TERMINAL_FONT_SIZE).accessibilityText('增大终端字号')
              .onClick(() => this.changeFont(TERMINAL_FONT_SIZE_STEP))
            if (this.operate) {
              Button('新建终端').height(40).enabled(!this.writing).onClick(() => this.newTab())
              Button('关闭终端').height(40).enabled(!this.writing && !!this.terminalId).onClick(() => this.confirmEnd())
            }
          }
        }.scrollable(ScrollDirection.Horizontal).width('100%')
      }
      Text(this.status + ' · ' + (this.thread.worktreePath || this.root)).fontSize(12)
        .fontColor($r('app.color.ui_muted')).width('100%').maxLines(2)
      if (this.denied) {
        Column({space:14}) {
          Text('在运行 T3 Code 的 Mac 上打开「配对手机并开启终端.command」，再扫描新配对码。')
            .fontColor($r('app.color.ui_text')).fontSize(15).lineHeight(24)
          Button('更新配对').height(42).onClick(() => this.onPair())
        }.padding(18).layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Web({src:$rawfile('terminal/index.html'),controller:this.controller})
          .javaScriptAccess(true).blockNetwork(true).fileAccess(false).domStorageAccess(false)
          .allowWindowOpenMethod(false).width('100%').layoutWeight(1)
          .onAreaChange((old: Area,current: Area) => {
            this.cols = Math.max(20,Math.floor(Number(current.width) / (this.font * 0.61)))
            this.rows = Math.max(5,Math.floor(Number(current.height) / (this.font * 1.22)))
          })
          .onPageEnd(() => { if (!this.ready) { this.ready = true; this.applyFont(); this.connect() } })
        if (this.operate) {
          Scroll() {
            Row({space:6}) {
              Button('Ctrl+C').fontSize(12).height(36).enabled(!!this.pid && !this.writing)
                .onClick(() => this.write('\u0003',false))
              ForEach(this.shortcuts,(key:TerminalShortcut) => {
                Button(key.label).fontSize(13).height(36).constraintSize({minWidth:40})
                  .enabled(!!this.pid && !this.writing).onClick(() => this.sendKey(key.data))
              },(key:TerminalShortcut) => key.label)
              Button('清屏').fontSize(13).height(36).enabled(!!this.pid && !this.writing)
                .onClick(() => this.clearOutput())
            }
          }.scrollable(ScrollDirection.Horizontal).width('100%')
        Row({space:8}) {
          TextInput({text:this.input,placeholder:'输入终端命令'}).layoutWeight(1).height(44).maxLength(65535)
            .enabled(!!this.pid && !this.writing).onChange((text: string) => { this.input = text })
            .onSubmit(() => this.write(this.input + '\r',true))
          Button('回车').height(42).enabled(!!this.pid && !this.writing).onClick(() => this.write(this.input + '\r',true))
        }.width('100%')
        }
      }
    }.width('100%').height('100%').padding(10).backgroundColor($r('app.color.ui_canvas'))
  }
}
