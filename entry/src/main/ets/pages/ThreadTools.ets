import { BackgroundPull, activeWatches, watchKey } from '../Wire'
import { PeerThread } from './PeerThread'
import { util } from '@kit.ArkTS'
import { pasteboard } from '@kit.BasicServicesKit'
import { Session, Thread, ThreadGroup, Project, validGroupName, PendingWork, threadTree, Command, Folder, FolderListing, listStatus } from '../Wire'
import { studioRead, taskWrite, fetchFolders, dispatch, fetchShell, sessionPermissions } from '../Studio'

interface ThreadArg { threadId:string }
interface Empty {}
interface MoveTarget { type:string; projectId?:string; path?:string }
interface MoveInput extends ThreadArg { target:MoveTarget }
interface ProjectChoice { id:string; title:string; workspaceRoot:string }
interface Target {
  environmentId:string; label:string; projectId?:string; reason?:string; projectSelectionRequired?:boolean; projectChoices?:ProjectChoice[]
}
interface Choices { options:Target[]; scratch?:boolean }
interface Handoff extends ThreadArg { environmentId:string; projectId?:string }
interface GuestLink { url:string }
interface GuestStatus extends ThreadArg { shareId:string; guestName?:string; expiresAt?:string }
interface Shares { shares:GuestStatus[] }
const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const fill = $r('app.color.ui_fill')
const accent = $r('app.color.ui_accent')

@Component
export struct ThreadTools {
  @Prop session:Session
  @Prop rows:Thread[]
  @Prop projects:Project[]
  @Prop ids:string[]
  @Prop initial:string
  showWatch:(item:BackgroundPull)=>void=()=>{}
  @State expandWatches:boolean=true
  @Prop canInterrupt:boolean=false
  @Prop waitingFor:string=''
  interrupt:(item:Thread)=>void=()=>{}
  inspectRun:(runId:string)=>void=()=>{}
  @State page:string = ''
  @State name:string = ''
  @State emoji:string = ''
  @State message:string = ''
  @State busy:boolean = false
  @State writable:boolean = false
  @State moveProjectRoot:boolean=false
  @State folder:string = ''
  @State folders:Folder[] = []
  @State choices:Target[] = []
  @State existing?:GuestStatus = undefined
  @State guestUrl:string = ''
  @State target?:Target = undefined
  @State loaded:boolean = false
  @State inspectorFull:boolean=false
  @State selectedAgent:string = ''
  @State selectedPeer:string = ''
  @State selectedPeerId:string = ''
  @State selectedTitle:string = ''
  private generation:number = 0
  private running:boolean = false
  close:() => void = () => {}
  navigate:(id:string) => void = () => {}
  backHandler:(fn?:() => void) => void = () => {}

  aboutToAppear():void {
    this.page = this.initial
    this.name = this.initial === '编辑分组' ? this.source()?.group?.name || '' : ''
    this.emoji = this.source()?.group?.icon?.emoji || ''
    this.backHandler(() => this.back())
    this.refresh()
  }

  aboutToDisappear():void { this.generation++; this.backHandler(undefined); this.guestUrl='' }

  source():Thread | undefined { return this.rows.find((t:Thread) => t.id === this.ids[0]) }

  back():void {
    if (this.running) return
    if (this.inspectorFull) { this.inspectorFull=false; return }
    if (this.selectedAgent || this.selectedPeerId) { this.selectedAgent=''; this.selectedPeerId=''; this.selectedPeer=''; return }
    if (this.page === '选择工作目录') { this.page=this.initial; this.generation++; this.busy=false; this.message=''; return }
    if (this.target) { this.target=undefined; return }
    this.close()
  }

  async refresh():Promise<void> {
    if (this.busy) return
    const rev = ++this.generation
    this.busy=true
    this.message=''
    this.loaded=false
    try {
      const scopes=await sessionPermissions(this.session)
      if (rev!==this.generation) return
      this.writable = scopes.includes('orchestration:operate')
      const input:ThreadArg = {threadId:this.ids[0]}
      if (this.page==='交接会话') {
        const result=await studioRead(this.session,'threadHandoff.options',input) as Choices
        if (rev!==this.generation) return
        this.choices=result.options
      }
      if (this.page==='访客共享') {
        const empty:Empty = {}
        const list=await studioRead(this.session,'guestShare.list',empty) as Shares
        if (rev!==this.generation) return
        this.existing=list.shares.find((item:GuestStatus) => item.threadId===input.threadId &&
          (!item.expiresAt || Date.parse(item.expiresAt)>Date.now()))
      }
      this.loaded=true
      if (!this.writable) this.message='当前连接为只读，无法保存更改'
    } catch (err) {
      if (rev===this.generation) this.message='无法读取当前 Studio 的数据，请检查连接和访问权限'
    } finally { if (rev===this.generation) this.busy=false }
  }

  groups():ThreadGroup[] {
    const groups = new Map<string,ThreadGroup>()
    for (const row of this.rows) {
      if (row.group && !row.archivedAt && !row.deletedAt && !row.settledAt) groups.set(row.group.id,row.group)
    }
    return Array.from(groups.values())
  }

  async saveGroup(group:ThreadGroup | null):Promise<void> {
    if (this.busy || !this.writable) return
    const revision = this.generation
    const items = this.rows.filter((t:Thread) => this.ids.includes(t.id))
    const session=this.session
    this.running=true
    this.busy=true
    let count=0
    try {
      const shell = await fetchShell(session,this.ids[0])
      for (const t of items) {
        if (revision!==this.generation) return
        const fresh = shell.threads.find((row:Thread) => row.id===t.id && !row.archivedAt && !row.deletedAt)
        if (!fresh || JSON.stringify(t.group ?? null)!==JSON.stringify(fresh.group ?? null)) continue
        if (JSON.stringify(group)!==JSON.stringify(t.group ?? null)) {
          const cmd:Command={type:'thread.group.set',commandId:util.generateRandomUUID(),threadId:t.id,group:group,
            expectedGroup:t.group ?? null,createdBy:'user',creationSource:'mobile'}
          await dispatch(session,cmd)
        }
        count++
      }
      if (count===this.ids.length && revision===this.generation) this.close()
      else this.message='部分分组已变化，已确认 '+count+' 条，请返回刷新'
    } catch (err) {
      if (revision===this.generation) this.message='已确认 '+count+' 条，其余未确认，请返回刷新'
    } finally { this.busy=false; this.running=false }
  }

  submitGroup():void {
    const name = this.name.trim()
    if (!validGroupName(this.name)) { this.message='请输入 1 至 80 个字符的分组名'; return }
    const editing=this.page==='编辑分组'
    const old = this.source()?.group
    const match = this.groups().find((g:ThreadGroup) => g.name.toLowerCase()===name.toLowerCase())
    if (!editing && match) { this.saveGroup(match); return }
    const group:ThreadGroup = {id:editing && old ? old.id : util.generateRandomUUID(),name:name}
    if (this.emoji) group.icon = {kind:'emoji',emoji:this.emoji}
    else if (this.emoji==='' && old?.icon && !old.icon.emoji && editing) group.icon=old.icon
    this.saveGroup(group)
  }

  async browse(path:string):Promise<void> {
    this.page='选择工作目录'
    this.busy=true
    const rev=++this.generation
    this.message=''
    try {
      const data:FolderListing=await fetchFolders(this.session,path)
      if (this.generation!==rev) return
      this.folder=data.parentPath
      this.folders=data.entries
    } catch(e) {
      if (this.generation===rev) this.message='无法读取该目录'
    } finally { if (this.generation===rev) this.busy=false }
  }

  confirm(title:string, body:string, method:string, input:Object):void {
    const generation=this.generation
    this.getUIContext().showAlertDialog({title:title,message:body,primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'确认',action:() => {
        if (generation===this.generation) this.submit(method,input)
      }}})
  }

  confirmCloseGuest():void {
    const share=this.existing
    const rev=this.generation
    if (!share || !share.shareId || !this.writable || this.busy) return
    this.getUIContext().showAlertDialog({title:'终止访客访问？',message:'此访客将立即失去会话访问权限。',
      primaryButton:{value:'返回',action:()=>{}},
      secondaryButton:{value:'确认终止',action:async () => {
        if (rev!==this.generation || this.busy || this.existing?.shareId!==share.shareId || !this.writable) return
        this.running=true
        this.busy=true
        try {
          const op:Command={type:'thread.guest-share.close',threadId:this.ids[0],commandId:util.generateRandomUUID(),
            createdBy:'user',creationSource:'mobile',shareId:share.shareId}
          await dispatch(this.session,op)
          if (rev===this.generation) this.close()
        } catch(e) {
          if (rev===this.generation) {this.message='操作未确认，请重新读取访客状态';this.loaded=false}
        } finally {this.running=false;this.busy=false}
      }}})
  }

  async submit(method:string,input:Object):Promise<void> {
    if (this.busy || !this.writable || !this.loaded) return
    this.running=true
    this.busy=true
    const rev=this.generation
    try {
      const answer=await taskWrite(this.session,method,input)
      if (rev!==this.generation) return
      if (method==='guestShare.create') {
        const url=(answer as GuestLink).url
        if (!url || !url.startsWith('https://')) throw new Error('未取得访客链接')
        this.guestUrl=url
        this.message='访客链接已生成，仅分享给指定访客'
      } else this.close()
    } catch(e) {
      if (rev===this.generation) {
        this.message='操作未确认，请先重新读取状态'
        this.loaded=false
      }
    } finally { this.running=false; this.busy=false }
  }

  move(type:string,title:string,projectId?:string,path?:string):void {
    const target:MoveTarget={type:type,projectId:projectId,path:path}
    const payload:MoveInput={threadId:this.ids[0],target:target}
    this.confirm(type==='project-directory' ? '更改整个项目的工作目录？' : '移动会话至 '+title+'？',
      type==='project-directory' ? '使用项目根目录的会话将改用 '+title+'。实际文件不会移动。' :
        '会话会保留，文件仍在原来的目录中。','threads.moveWorkspace',payload)
  }

  handoff(option:Target,projectId?:string):void {
    if (option.reason && !option.projectSelectionRequired) return
    if (!projectId && option.projectSelectionRequired) { this.target=option; return }
    const input:Handoff={threadId:this.ids[0],environmentId:option.environmentId,projectId:projectId || option.projectId || undefined}
    this.confirm('交接到 '+option.label+'？','目标环境将收到会话内容并继续处理。','threadHandoff.start',input)
  }

  agentRows():Thread[] { return threadTree(this.ids[0],this.rows) }
  watches():BackgroundPull[] { return activeWatches((this.source()?.pullRequests || []) as BackgroundPull[]) }
  pending():PendingWork[] {
    const watches=this.watches().map((item:BackgroundPull)=>watchKey(item))
    return ((this.source()?.pendingBackgroundTasks || []) as PendingWork[]).filter((job:PendingWork)=>!watches.includes(job.taskId))
  }

  @Builder
  link(title:string,subtitle:string,action:() => void,enabled:boolean=true) {
    Button({type:ButtonType.Normal}) {
      Column({space:4}) {
        Text(title).fontSize(16).fontColor(ink).maxLines(2)
        if (subtitle) Text(subtitle).fontSize(13).fontColor(grey).maxLines(3)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').padding(12).backgroundColor(fill).borderRadius(12).enabled(enabled && !this.busy)
      .onClick(action)
  }

  @Builder
  groupForm() {
    TextInput({text:this.name,placeholder:'分组名称'}).maxLength(80).onChange((v:string) => { this.name=v })
    Scroll() {
      Row({space:6}) {
        ForEach(['','📂','💻','🔧','🔬','✍️','🧭','🌱','⭐','📌'],(v:string) => {
          Button(v || '清除').fontSize(v ? 20 : 14).height(44).fontColor(ink)
            .backgroundColor(this.emoji===v ? $r('app.color.ui_selected') : fill).onClick(() => { this.emoji=v })
        })
      }
    }.scrollable(ScrollDirection.Horizontal).width('100%')
    Button('保存分组').enabled(this.writable && !this.busy && validGroupName(this.name)).onClick(() => this.submitGroup())
    if (this.page==='加入分组') {
      ForEach(this.groups(),(g:ThreadGroup) => {
        this.link((g.icon?.emoji || '')+g.name,'',() => this.saveGroup(g),this.writable)
      },(g:ThreadGroup) => g.id)
    }
    if (this.source()?.group) {
      Button(this.page==='编辑分组'?'解散分组':'移出分组').enabled(this.writable && !this.busy)
        .onClick(() => this.getUIContext().showAlertDialog({title:'取消选中会话的分组？',message:'会话将保留。',
          primaryButton:{value:'返回',action:()=>{}},secondaryButton:{value:'确认',action:()=>this.saveGroup(null)}}))
    }
  }

  peer(type:string):void {
    const row=this.source()
    const from=type==='parent' ? row?.delegatedFrom : row?.movedFrom
    const env=type==='target' ? row?.handoff?.environmentId : from?.environmentId
    const id=type==='target' ? row?.handoff?.threadId : from?.threadId
    if (!env || !id) return
    this.selectedTitle=type==='target' ? row?.handoff?.label || '交接会话' : from?.title || '关联会话'
    this.selectedPeer=env
    this.selectedPeerId=id
  }

  @Builder
  agentList() {

      if (this.source()?.delegatedFrom) {
        this.link(this.source()?.delegatedFrom?.title || '上级代理','其他环境 · 只读',() => this.peer('parent'))
      }
      if (this.source()?.movedFrom) {
        this.link('原始会话','交接前的只读记录',() => this.peer('source'))
      }
      if (this.source()?.handoff?.threadId) {
        this.link(this.source()?.handoff?.label || '交接后的会话','在其他环境中查看',() => this.peer('target'))
      }
      if (this.page==='后台工作') {
        if (this.watches().length) {
          Button('监视的 PR · '+this.watches().length+(this.expandWatches?'  收起':'  展开'))
            .onClick(() => { this.expandWatches=!this.expandWatches })
          ForEach(this.watches().slice(0,this.expandWatches?this.watches().length:3),(pr:BackgroundPull) => {
            this.link(pr.repository+' #'+pr.number,pr.snapshot?.title || pr.host,() => this.showWatch(pr))
          },(pr:BackgroundPull) => watchKey(pr))
        }
        ForEach(this.pending(),(job:PendingWork) => {
          this.link((job.needsUserAction?'等待处理 · ':'')+(job.description || job.command || job.kind),
            job.taskId,() => this.navigate(job.childThreadId || job.sourceThreadId || ''),!!job.childThreadId || !!job.sourceThreadId)
        },(job:PendingWork) => job.taskId)
      }
      ForEach(this.agentRows(),(item:Thread) => {
        this.link(item.title,String(listStatus(item))+' · '+(this.rows.find((other:Thread) =>
          other.id===item.lineage?.parentThreadId)?.title || '主会话'),() => { this.selectedAgent=item.id })
        if (item.workflowRun?.runId && item.workflowRun?.environmentId===this.session.environmentId) {
          Button('查看运行 · '+item.workflowRun!.step).onClick(() => this.inspectRun(item.workflowRun!.runId))
        } else if (!item.workflowRun && item.activeRunId && !item.latestRunStopRequested && this.writable && this.canInterrupt) {
          Button('停止子代理 · '+item.title).enabled(!this.busy && this.waitingFor!==item.activeRunId)
            .onClick(() => this.interrupt(item))
        }
      },(item:Thread) => item.id)
      if (!this.source()?.delegatedFrom && !this.source()?.movedFrom && !this.source()?.handoff?.threadId && !this.agentRows().length && (this.page==='子代理' || (!this.pending().length && !this.watches().length))) {
        Text('暂无'+this.page).fontColor(grey)
      }
  }

  @Builder
  body() {
    if (this.page==='加入分组' || this.page==='编辑分组') {
      this.groupForm()
    } else if (this.page==='工作空间') {
      Text('文件保留在原目录，新消息使用新的工作目录。').fontColor(grey)
      this.link('修改项目目录','更改当前项目的根路径，影响同项目会话',() =>{ this.moveProjectRoot=true;this.browse('~/') },
        this.writable && !this.source()?.worktreePath && this.projects.some((p:Project) => p.id===this.source()?.projectId && !p.archivedAt))
      this.link('选择文件夹',this.source()?.worktreePath || '自定义目录',() => { this.moveProjectRoot=false; this.browse('~/') },this.writable)
      this.link('不使用项目继续','创建空白工作目录',() => this.move('scratch','空白目录'),this.writable)
      ForEach(this.projects.filter((v:Project)=>!v.archivedAt && !!v.workspaceRoot),(item:Project) => {
        this.link(item.title,item.workspaceRoot || '',() => this.move('project',item.title,item.id),this.writable &&
          (this.source()?.projectId!==item.id || !!this.source()?.worktreePath))
      },(item:Project) => item.id)
    } else if (this.page==='选择工作目录') {
      if (this.folder) {
        Text(this.folder).fontColor(grey)
        Button('使用当前目录').enabled(!this.busy).onClick(() => this.move(this.moveProjectRoot?'project-directory':'directory',this.folder,undefined,this.folder))
        Button('上一级').enabled(!this.busy).onClick(() => this.browse(this.folder.substring(0,this.folder.lastIndexOf('/')) || '/'))
      }
      ForEach(this.folders,(f:Folder) => {
        this.link(f.name,'',() => this.browse(f.fullPath))
      },(f:Folder) => f.fullPath)
    } else if (this.page==='交接会话') {
      if (this.target) {
        ForEach(this.target.projectChoices || [],(project:ProjectChoice) => {
          this.link(project.title,project.workspaceRoot,() => this.handoff(this.target!,project.id),this.writable)
        },(v:ProjectChoice) => v.id)
      } else {
        if (!this.choices.length) Text('暂无已连接的目标环境').fontColor(grey)
        ForEach(this.choices,(choice:Target) => {
          this.link(choice.label,choice.reason || '已连接',() => this.handoff(choice),
            this.writable && (!choice.reason || !!choice.projectSelectionRequired))
        },(v:Target) => v.environmentId)
      }
    } else if (this.page==='访客共享') {
      if (this.guestUrl) {
        Text('复制访客链接').fontColor(accent).fontSize(17).padding(12).onClick(() => {
          const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,this.guestUrl)
          pasteboard.getSystemPasteboard().setData(data).then(() => { this.message='已复制' })
            .catch(() => { this.message='无法复制链接' })
        })
      } else {
        if (this.existing) Text((this.existing.guestName || '等待访客加入')+' · '+(this.existing.expiresAt || '有效')).fontColor(ink)
        if (this.existing) {
          Button('终止访客访问').enabled(this.writable && !this.busy)
            .onClick(() => this.confirmCloseGuest())
        }
        if (this.source()?.pendingGuestMessageCount) {
          Text('请先处理待确认的访客消息').fontColor(grey)
        } else {
          Button(this.existing?'创建替换链接':'创建访客链接').enabled(this.writable && !this.busy)
            .onClick(() => {
              const request:ThreadArg={threadId:this.ids[0]}
              this.confirm('创建访客链接？','链接有效期 24 小时，替换将结束现有访客访问。','guestShare.create',request)
            })
        }
      }
    } else {
      this.agentList()
    }
  }

  build() {
    if (this.selectedAgent || this.selectedPeerId) {
      PeerThread({session:this.session,full:$inspectorFull,targetId:this.selectedPeerId || this.selectedAgent,environment:this.selectedPeer,
        title:this.selectedPeerId ? this.selectedTitle : (this.rows.find((row:Thread) => row.id===this.selectedAgent)?.title || '子代理'),
        exit:() => this.back(), openThread:(id:string) => this.navigate(id)})
    } else {
    Column() {
      Row({space:8}) {
        Button('‹').height(44).width(44).backgroundColor(Color.Transparent).fontColor(ink).fontSize(23)
          .enabled(!this.running).onClick(() => this.back())
        Text(this.selectedAgent ? '关联会话' : this.page).fontSize(21).fontColor(ink).layoutWeight(1)
      }.width('100%').padding(8)
      Scroll() {
        Column({space:10}) {
          if (this.message) Text(this.message).fontColor(grey)
          if (this.busy) LoadingProgress().width(32).height(32)
          else if (!this.loaded) Button('重新读取').onClick(() => this.refresh())
          else this.body()
        }.width('100%').constraintSize({maxWidth:640}).padding(14).alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%')
    }.width('100%').height('100%').backgroundColor($r('app.color.ui_canvas'))
    }
  }
}
