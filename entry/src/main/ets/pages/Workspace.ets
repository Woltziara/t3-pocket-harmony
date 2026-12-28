import { common } from '@kit.AbilityKit'
import { markdownBlocks, markdownLink, MarkdownBlock } from '../Markdown'
import { studioRead } from '../Studio'
import { Project, Session } from '../Wire'

interface ProjectEntry { path: string; kind: string }
interface ProjectEntries { entries: ProjectEntry[]; truncated: boolean }
interface WorkspacePath { cwd: string; directoryPath?: string; relativePath?: string }
interface ProjectFile { relativePath: string; contents: string; byteLength: number; truncated: boolean }
interface SourceEntry { projectId: string; title: string; host: string; url: string }
interface PullRequest extends SourceEntry { number: number; repository: string; state: string }
interface Issue extends SourceEntry { key: string; displayKey: string; scope: string; tracker: string }
interface SourceProblem { projectId: string; projectTitle: string; message: string }
interface PullRequests { entries: PullRequest[]; errors: SourceProblem[]; nextCursors: Record<string,string> }
interface Issues { entries: Issue[]; errors: SourceProblem[]; nextCursors: Record<string,string> }
interface SourceQuery { projectId: string; state: string; limit: number; query?: string; cursors?: Record<string,string> }
interface PullRequestRef { projectId: string; repository: string; number: number; host: string }
interface IssueRef { projectId: string; host: string; tracker: string; scope: string; key: string }
interface SourceComment { id: string; body: string }
interface SourceDetail extends SourceEntry {
  body: string; number?: number; repository?: string; key?: string
  changedFiles?: number; additions?: number; deletions?: number; comments?: SourceComment[]
}

const ink = $r('app.color.ui_text')
const accent = $r('app.color.ui_accent')
const grey = $r('app.color.ui_muted')
const paper = $r('app.color.ui_canvas')
const fill = $r('app.color.ui_fill')
const amber = $r('app.color.ui_attention')

@Component
export struct Workspace {
  @Prop project: Project
  @Prop session: Session
  @Prop pullRequests: boolean = false
  @Prop issues: boolean = false
  onExit: () => void = () => {}
  @State mode: string = 'files'
  @State directory: string = ''
  @State entries: ProjectEntry[] = []
  @State file?: ProjectFile = undefined
  @State pr: PullRequest[] = []
  @State issue: Issue[] = []
  @State cursors: Record<string,string> = {}
  @State source?: SourceDetail = undefined
  @State filter: string = 'open'
  @State query: string = ''
  @State busy: boolean = false
  @State error: string = ''
  @State partial: boolean = false
  private revision: number = 0

  aboutToAppear(): void { this.readDirectory('') }
  aboutToDisappear(): void { this.revision++ }
  readablePath(path: string): boolean {
    return !/[\\\u0000-\u001f]/.test(path) && !path.startsWith('/') &&
      (path === '' || path.split('/').every((part: string) => part !== '..' && part !== '.' && !!part))
  }
  setMode(mode: string): void {
    this.mode = mode
    this.file = undefined
    this.source = undefined
    this.error = ''
    this.query = ''
    this.filter = 'open'
    this.partial = false
    this.revision++
    if (mode === 'files') this.readDirectory(this.directory)
    else this.readSourceList()
  }
  async readDirectory(path: string): Promise<void> {
    if (!this.project.workspaceRoot || !this.readablePath(path)) return
    const generation = ++this.revision
    const payload: WorkspacePath = {cwd:this.project.workspaceRoot,directoryPath:path || undefined}
    this.file = undefined
    this.busy = true
    this.error = ''
    try {
      const result = await studioRead(this.session,'projects.listEntries',payload) as ProjectEntries
      if (generation !== this.revision) return
      if (!Array.isArray(result.entries)) throw new Error('Studio 未返回目录')
      this.directory = path
      this.entries = result.entries.filter((entry: ProjectEntry) => !!entry?.path && this.readablePath(entry.path))
      this.partial = result.truncated
    } catch (e) {
      if (generation === this.revision) this.error = '暂时无法读取此目录，请检查 Studio 的文件权限'
    } finally { if (generation === this.revision) this.busy = false }
  }
  async readFile(path: string): Promise<void> {
    if (!path || !this.project.workspaceRoot || !this.readablePath(path)) return
    const generation = ++this.revision
    const payload: WorkspacePath = {cwd:this.project.workspaceRoot,relativePath:path}
    this.busy = true
    this.error = ''
    try {
      const result = await studioRead(this.session,'projects.readFile',payload) as ProjectFile
      if (generation !== this.revision) return
      if (result.relativePath !== path || typeof result.contents !== 'string') throw new Error('文件记录不匹配')
      this.file = result
    } catch (e) {
      if (generation === this.revision) this.error = 'Studio 未返回文本文件。文件可能已移除或当前连接没有读取权限。'
    } finally { if (generation === this.revision) this.busy = false }
  }
  async readSourceList(more: boolean = false): Promise<void> {
    const mode = this.mode
    const generation = ++this.revision
    const query: SourceQuery = {projectId:this.project.id,state:this.filter,limit:35,
      query:this.query.trim() || undefined,cursors:more ? this.cursors : undefined}
    this.busy = true
    this.error = ''
    this.source = undefined
    try {
      const data = await studioRead(this.session,mode === 'pr' ? 'pullRequests.list' : 'issues.list',query)
      if (generation !== this.revision) return
      const problems = (data as Issues).errors
      this.cursors = (data as Issues).nextCursors ?? {}
      if (mode === 'pr') {
        const rows = (data as PullRequests).entries.filter((row: PullRequest) => row.projectId === this.project.id)
        const prior = more ? this.pr : []
        this.pr = prior.concat(rows.filter((row: PullRequest) => !prior.some((entry: PullRequest) =>
          entry.host === row.host && entry.repository === row.repository && entry.number === row.number)))
      } else {
        const rows = (data as Issues).entries.filter((row: Issue) => row.projectId === this.project.id)
        const prior = more ? this.issue : []
        this.issue = prior.concat(rows.filter((row: Issue) => !prior.some((entry: Issue) =>
          entry.host === row.host && entry.scope === row.scope && entry.key === row.key)))
      }
      if (problems?.length) this.error = problems.filter((entry: SourceProblem) => entry.projectId === this.project.id)
        .map((entry: SourceProblem) => entry.message).join('\n')
    } catch (e) {
      if (generation === this.revision) this.error = 'Studio 无法读取当前项目的列表，请检查源连接和权限'
    } finally { if (generation === this.revision) this.busy = false }
  }
  async readSource(row: PullRequest | Issue): Promise<void> {
    if (row.projectId !== this.project.id) return
    const generation = ++this.revision
    this.busy = true
    this.error = ''
    try {
      let data: SourceDetail
      if (this.mode === 'pr') {
        const pr = row as PullRequest
        const payload: PullRequestRef = {projectId:pr.projectId,host:pr.host,repository:pr.repository,
          number:pr.number}
        data = await studioRead(this.session,'pullRequests.detail',payload) as SourceDetail
        if (data.number !== pr.number || data.repository !== pr.repository) throw new Error('PR 不匹配')
      } else {
        const issue = row as Issue
        const payload: IssueRef = {projectId:issue.projectId,host:issue.host,tracker:issue.tracker,scope:issue.scope,key:issue.key}
        data = await studioRead(this.session,'issues.detail',payload) as SourceDetail
        if (data.key !== issue.key) throw new Error('问题不匹配')
      }
      if (generation === this.revision && data.projectId === this.project.id) this.source = data
    } catch (e) {
      if (generation === this.revision) this.error = 'Studio 未返回该项目的详情'
    } finally { if (generation === this.revision) this.busy = false }
  }
  back(): void {
    if (this.source || this.file) {
      this.revision++
      this.file = undefined
      this.source = undefined
      this.busy = false
    } else if (this.mode === 'files' && this.directory) {
      this.readDirectory(this.directory.split('/').slice(0,-1).join('/'))
    } else this.onExit()
  }
  openSource(url: string): void {
    if (!markdownLink(url)) return
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    this.getUIContext().showAlertDialog({title:'打开原始页面',message:url,
      primaryButton:{value:'返回',action:() => {}},
      secondaryButton:{value:'打开',action:() => { context.openLink(url).catch(() => { this.error = '无法打开链接' }) }}})
  }

  @Builder
  entry(title: string,subtitle: string,action: () => void) {
    Button() {
      Column({space:4}) {
        Text(title).fontSize(15).fontColor(ink).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis})
        if (subtitle) Text(subtitle).fontSize(12).fontColor(grey)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').constraintSize({minHeight:44}).padding(9).backgroundColor(fill).enabled(!this.busy).onClick(action)
  }
  @Builder
  textBlocks(source: string) {
    ForEach(markdownBlocks(source.slice(0,160000)),(block: MarkdownBlock) => {
      if (block.kind === 'rule') Divider()
      else Text(block.text).fontSize(block.kind === 'heading' ? 22 - block.level : 14)
        .fontFamily(block.kind === 'code' ? 'monospace' : 'sans-serif').width('100%').fontColor(ink)
        .copyOption(CopyOptions.LocalDevice)
    },(block: MarkdownBlock) => JSON.stringify([block.start,block.text]))
    if (source.length > 160000) Text('本页内容已截断').fontColor(amber).fontSize(13)
  }
  build() {
    Column() {
      Row({space:8}) {
        Button('‹').height(42).fontSize(22).fontColor(accent).backgroundColor(fill)
          .accessibilityText('返回').onClick(() => this.back())
        Text(this.project.title).fontSize(20).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
      }.width('100%').padding(12)
      Row({space:5}) {
        Button('文件').fontColor(accent).backgroundColor(fill).onClick(() => this.setMode('files'))
        if (this.pullRequests) Button('PR').fontColor(accent).backgroundColor(fill).onClick(() => this.setMode('pr'))
        if (this.issues) Button('问题').fontColor(accent).backgroundColor(fill).onClick(() => this.setMode('issues'))
      }.width('100%').padding({left:12,right:12,bottom:6})
      if (this.error) Text(this.error).width('100%').padding(12).fontColor(amber).fontSize(13)
      if (this.busy) LoadingProgress().width(25).height(25).color(accent)
      if (this.mode !== 'files' && !this.source) {
        Row({space:6}) {
          TextInput({placeholder:'搜索当前项目',text:this.query}).layoutWeight(1).maxLength(200)
            .onChange((value: string) => { this.query = value })
            .onSubmit(() => this.readSourceList())
          Select([{value:'打开'},{value:'关闭'},{value:'全部'}]).selected(this.filter === 'open' ? 0 : this.filter === 'closed' ? 1 : 2)
            .onSelect((index: number) => { this.filter = ['open','closed','all'][index]; this.readSourceList() })
          Button('搜索').fontColor(accent).backgroundColor(fill).onClick(() => this.readSourceList())
        }.width('100%').padding({left:12,right:12})
      }
      Scroll() {
        Column({space:6}) {
          if (this.file) {
            Text(this.file.relativePath).fontSize(16).fontWeight(FontWeight.Bold).fontColor(ink)
            if (this.file.truncated) Text('Studio 返回了文件预览').fontSize(13).fontColor(amber)
            if (/\.(md|markdown)$/i.test(this.file.relativePath)) this.textBlocks(this.file.contents)
            else {
              Text(this.file.contents.slice(0,160000)).width('100%').fontFamily('monospace').fontSize(13)
                .fontColor(ink).copyOption(CopyOptions.LocalDevice)
              if (this.file.contents.length > 160000) Text('本页内容已截断').fontColor(amber)
            }
          } else if (this.source) {
            Text(this.source.title).fontColor(ink).fontSize(19).fontWeight(FontWeight.Bold)
            if (this.source.changedFiles !== undefined) {
              Text(this.source.changedFiles + ' 个文件 · +' + this.source.additions + ' −' + this.source.deletions)
                .fontSize(13).fontColor(grey)
            }
            if (markdownLink(this.source.url)) this.entry('打开原始页面','',() => this.openSource(this.source?.url || ''))
            this.textBlocks(this.source.body)
            ForEach(this.source.comments ?? [],(comment: SourceComment) => {
              Divider()
              this.textBlocks(comment.body)
            },(comment: SourceComment) => comment.id)
          } else if (this.mode === 'files') {
            Text(this.directory || '项目根目录').fontSize(14).fontColor(grey)
            if (this.partial) Text('Studio 仅返回部分目录项').fontSize(13).fontColor(amber)
            if (!this.entries.length && !this.busy && !this.error) Text('此目录为空').fontSize(14).fontColor(grey)
            ForEach(this.entries,(entry: ProjectEntry) => {
              this.entry(entry.path.split('/').pop() || entry.path,entry.kind === 'directory' ? '文件夹' : '',
                () => { if (entry.kind === 'directory') this.readDirectory(entry.path); else this.readFile(entry.path) })
            },(entry: ProjectEntry) => entry.path)
          } else {
            if (this.mode === 'pr') {
              ForEach(this.pr,(pr: PullRequest) => {
                this.entry('#' + pr.number + ' · ' + pr.title,pr.repository + ' · ' + pr.state,() => this.readSource(pr))
              },(pr: PullRequest) => JSON.stringify([pr.host,pr.repository,pr.number]))
            } else {
              ForEach(this.issue,(issue: Issue) => {
                this.entry(issue.displayKey + ' · ' + issue.title,issue.scope,() => this.readSource(issue))
              },(issue: Issue) => JSON.stringify([issue.host,issue.scope,issue.key]))
            }
            if (!(this.mode === 'pr' ? this.pr.length : this.issue.length) && !this.busy && !this.error) {
              Text('当前条件没有匹配结果').fontColor(grey).fontSize(14)
            }
            if (Object.keys(this.cursors).length) {
              Button('更多结果').fontColor(accent).backgroundColor(fill).enabled(!this.busy)
                .onClick(() => this.readSourceList(true))
            }
          }
        }.width('100%').constraintSize({maxWidth:780}).padding(12).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(paper)
  }
}
