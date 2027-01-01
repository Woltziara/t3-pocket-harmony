import { Session, Model, ProviderCatalog, ModelControl, OptionChoice, optionLabel, modelControls, selectModelOption } from '../Wire'
import { sessionPermissions, studioRead, taskWrite } from '../Studio'
import { TaskDraft, TaskFolder, TaskRef, TaskRefs, needsCheckout, checkoutTarget, taskRepositories, selectedPaths } from './TaskDraft'

interface TaskQuery { cwd:string; limit:number; query?:string; cursor?:number; refKind?:string; refresh?:boolean }
interface TaskSwitch { cwd:string; refName:string }
interface TaskSwitched { refName:string | null }
interface TaskProject { projectId:string }
interface TaskFolders { folders:TaskFolder[] }

const textColor = $r('app.color.ui_text')
const detail = $r('app.color.ui_muted')
const tint = $r('app.color.ui_accent')
const surface = $r('app.color.ui_fill')

@Component
export struct TaskContext {
  @Prop session: Session
  @Prop projectId: string = ''
  @Prop cwd: string = ''
  @Prop providers: ProviderCatalog[] = []
  @Prop model: Model
  @Link pending: boolean
  @Link draft: TaskDraft
  @State page: string = ''
  @State error: string = ''
  @State search: string = ''
  @State loading: boolean = false
  @State branches: TaskRef[] = []
  @State folders: TaskFolder[] = []
  @State cursor: number = -1
  @State root: boolean = false
  private generation: number = 0

  aboutToDisappear(): void { this.generation++ }

  async refs(more:boolean = false): Promise<void> {
    const ticket = ++this.generation
    this.loading = true
    this.error = ''
    if (!more) { this.branches = []; this.cursor = -1 }
    const input: TaskQuery = {cwd:this.cwd,limit:100}
    if (this.search.trim()) input.query = this.search.trim().slice(0,4096)
    if (more) input.cursor = this.cursor
    else input.refresh = true
    try {
      const result = await studioRead(this.session,'vcs.listRefs',input) as TaskRefs
      if (ticket !== this.generation) return
      if (!result.isRepo) throw new Error('当前项目没有 Git 仓库')
      this.branches = this.branches.concat(result.refs)
      this.cursor = result.nextCursor ?? -1
      this.root = result.isAtRepositoryRoot === true
    } catch (e) {
      if (ticket === this.generation) this.error = (e as Error).message
    } finally {
      if (ticket === this.generation) this.loading = false
    }
  }

  async selectRef(row: TaskRef): Promise<void> {
    if (this.pending || this.loading) return
    this.pending = true
    this.error = ''
    try {
      let name = row.name
      let path = checkoutTarget(row,this.root,this.draft.worktree)
      if (needsCheckout(row,this.draft.worktree)) {
        const ticket=this.generation
        if (!(await sessionPermissions(this.session)).includes('source-control:write')) throw new Error('当前连接缺少源码写入权限')
        const localName = row.isRemote ? row.name.substring(row.name.indexOf('/')+1) : row.name
        const query: TaskQuery = {cwd:this.cwd,limit:100,refKind:'local',query:localName,refresh:true}
        let reused = false
        while (true) {
          const page = await studioRead(this.session,'vcs.listRefs',query) as TaskRefs
          const local = page.refs.find((ref:TaskRef) => ref.name === localName)
          if (local && (!row.isRemote || local.upstreamRef === 'refs/remotes/'+row.name) && (local.current || local.worktreePath)) {
            name = local.name
            path = checkoutTarget(local,page.isAtRepositoryRoot,false)
            reused = true
          }
          if (local || page.nextCursor === null) break
          if (!Number.isInteger(page.nextCursor) || page.nextCursor <= (query.cursor ?? -1)) throw new Error('Studio 分支分页无效')
          query.cursor = page.nextCursor
          query.refresh = undefined
        }
        if (!reused) {
          if (ticket !== this.generation) return
          const input: TaskSwitch = {cwd:this.cwd,refName:row.name}
          const switched = await taskWrite(this.session,'vcs.switchRef',input) as TaskSwitched
          name = switched.refName ?? row.name
        }
      }
      this.draft.branch = name
      this.draft.worktreePath = path
      this.page = ''
    } catch (e) { this.error = (e as Error).message }
    finally { this.pending = false }
  }

  async repositories(): Promise<void> {
    const ticket = ++this.generation
    this.page = '仓库'
    this.error = ''
    this.loading = true
    this.folders = []
    this.draft.repositoryCount = -1
    try {
      const input: TaskProject = {projectId:this.projectId}
      const result = await studioRead(this.session,'workspace.listFolders',input) as TaskFolders
      if (ticket !== this.generation) return
      this.folders = taskRepositories(result.folders)
      this.draft.repositoryCount = this.folders.length
      if (this.draft.repositories !== undefined) this.draft.repositories = this.chosen()
    } catch (e) {
      if (ticket === this.generation) this.error = (e as Error).message
    } finally {
      if (ticket === this.generation) this.loading = false
    }
  }

  chosen(): string[] {
    return selectedPaths(this.folders,this.draft.repositories)
  }

  @Builder
  action(label:string, perform:() => void) {
    Button(label).width('100%').height(44).backgroundColor(surface).fontColor(tint).fontSize(14)
      .enabled(!this.pending).onClick(() => perform())
  }

  @Builder
  branchList() {
    TextInput({placeholder:'搜索分支',text:this.search}).width('100%').height(44).fontColor(textColor)
      .enabled(!this.pending).onChange((value:string) => { this.search=value; this.refs() })
    if (this.draft.worktree) {
      this.action((this.draft.fromOrigin ? '✓ ' : '') + '从远端开始',() => { this.draft.fromOrigin=!this.draft.fromOrigin })
    }
    if (!this.loading && !this.error && !this.branches.length) {
      Text(this.search ? '未找到匹配分支' : '暂无分支').fontColor(detail)
    }
    ForEach(this.branches,(row:TaskRef) => {
      Button(((this.draft.branch ? this.draft.branch === row.name : row.current) ? '✓ ' : '') + row.name +
        (row.current ? ' · 当前' : row.worktreePath ? ' · 工作树' : row.isRemote ? ' · 远端' : ''))
        .fontColor(textColor).width('100%').height(44).fontSize(14).backgroundColor(surface)
        .enabled(!this.pending && !this.loading).onClick(() => {
          if (needsCheckout(row,this.draft.worktree)) {
            AlertDialog.show({title:'切换项目分支',message:'将在 Studio 检出 ' + row.name + '，影响此目录的其他会话。',
              primaryButton:{value:'取消',action:() => {}},secondaryButton:{value:'检出',action:() => { this.selectRef(row) }}})
          } else this.selectRef(row)
        })
    },(row:TaskRef) => JSON.stringify(row))
    if (this.cursor >= 0 && !this.loading) { this.action('更多分支',() => { this.refs(true) }) }
  }

  @Builder
  repositoryList() {
    if (this.folders.length) {
      Text(this.folders.length > 8 && this.draft.repositories === undefined ?
        '须明确选择仓库，或选择清空' : '每个选中的仓库都会在会话分支上创建工作树').fontColor(detail).fontSize(13)
      Row({space:8}) {
        Button('全选').layoutWeight(1).enabled(!this.pending && this.chosen().length < this.folders.length)
          .onClick(() => { this.draft.repositories=this.folders.map((row:TaskFolder) => row.path) })
        Button('清空').layoutWeight(1).enabled(!this.pending && (this.draft.repositories === undefined || !!this.chosen().length))
          .onClick(() => { this.draft.repositories=[] })
      }
      ForEach(this.folders,(row:TaskFolder) => {
        Row({space:8}) {
          Checkbox().select(this.chosen().includes(row.path)).enabled(!this.pending)
            .onChange((checked:boolean) => {
              const current = this.chosen()
              if (checked !== current.includes(row.path)) {
                this.draft.repositories = checked ? current.concat([row.path]) : current.filter((path:string) => path !== row.path)
              }
            })
          Text(row.name + '\n' + row.path).layoutWeight(1).fontColor(textColor).fontSize(14)
        }.width('100%').constraintSize({minHeight:48})
      },(row:TaskFolder) => row.path)
    } else if (!this.loading && !this.error) { Text('项目未跟踪其他 Git 仓库').fontColor(detail) }
  }

  @Builder
  settings() {
    Text('权限').fontColor(detail)
    ForEach(this.providers.find((p:ProviderCatalog) => p.instanceId === this.model.instanceId)?.supportedRuntimeModes ?? [],
      (mode:string) => {
        this.action(((this.draft.mode || 'approval-required') === mode ? '✓ ' : '') + mode,() => { this.draft.mode=mode })
      })
    if (this.providers.find((p:ProviderCatalog) => p.instanceId === this.model.instanceId)?.showInteractionModeToggle) {
      this.action(this.draft.interaction === 'plan' ? '✓ 计划模式' : '默认模式',() => {
        this.draft.interaction=this.draft.interaction === 'plan' ? '' : 'plan'
      })
    }
    ForEach(modelControls(this.providers,this.model),(control:ModelControl) => {
      Text(control.label).fontColor(detail).width('100%')
      if (control.type === 'select') {
        this.action('默认',() => { this.draft.model=selectModelOption(this.draft.model ?? this.model,control.id) })
        ForEach(control.options ?? [],(choice:OptionChoice) => {
          this.action(((this.draft.model ?? this.model).options?.some(item => item.id === control.id && item.value === choice.id)
            ? '✓ ' : '')+optionLabel(choice),() => {
            this.draft.model=selectModelOption(this.draft.model ?? this.model,control.id,choice.id)
          })
        })
      } else if (control.type === 'boolean') {
        Toggle({type:ToggleType.Switch,isOn:(this.draft.model ?? this.model).options?.some(item => item.id === control.id && item.value === true)})
          .enabled(!this.pending).onChange((value:boolean) => {
            this.draft.model=selectModelOption(this.draft.model ?? this.model,control.id,value)
          })
      }
    })
  }

  build() {
    Column({space:8}) {
      if (!this.page) {
        this.action('会话设置 · ' + (this.draft.mode || '需审批'),() => { this.page='会话设置' })
        if (this.cwd) {
          this.action((this.draft.worktree ? '新工作树' : '本地')+' · '+(this.draft.branch || '选择分支'),() => {
            this.page='分支'; this.search=''; this.refs()
          })
          this.action(this.draft.worktree ? '切回本地' : '使用新工作树',() => {
            this.draft.worktree=!this.draft.worktree
            this.draft.branch=''; this.draft.worktreePath=''
            if (this.draft.worktree) this.repositories()
          })
          if (this.draft.worktree) {
            this.action('仓库 · '+(this.draft.repositories === undefined ? '默认' : this.draft.repositories.length.toString()),
              () => { this.repositories() })
          }
        }
      } else {
        this.action('‹  '+this.page+' · 返回草稿',() => {
          this.generation++; this.page=''; this.error=''; this.loading=false
        })
        if (this.page === '分支') { this.branchList() }
        else if (this.page === '仓库') { this.repositoryList() }
        else { this.settings() }
        if (this.loading) { Text('读取中…').fontColor(detail) }
        if (this.error) {
          Text(this.error).fontColor(detail)
          this.action('重试读取',() => {
            if (this.page === '分支') this.refs()
            else this.repositories()
          })
        }
      }
    }.width('100%')
  }
}
