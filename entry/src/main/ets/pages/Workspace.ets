import { pasteboard } from '@kit.BasicServicesKit'
import { ReviewPanel } from './ReviewPanel'
import { ReviewFilters } from './ReviewFilters'
import { FilterScope, SourceQuery, listRequest } from './ReviewData'
import { BookReader } from './BookReader'
import { FULL_THREAD_FILE_BYTES, sourcePages, documentKind, sourceFragments, isTableFile, markdownPreview, tablePreview, TablePreview } from '../FilePreview'
import { DocumentMedia } from './DocumentMedia'
import { TreeEntry, VisibleEntry, FileTreeQuery, FileSearchQuery, readablePath, directoryChildren, visibleFileTree, listDirectoryInput } from '../FileTree'
import { common } from '@kit.AbilityKit'
import { SearchField } from './SearchField'
import { displayBlocks, documentTarget, mediaKind, inlineParts, RichPart, isMarkdownPreviewFile, markdownBlocks, markdownLink, MarkdownBlock, MarkdownSpan } from '../Markdown'
import { studioRead, fullThreadText } from '../Studio'
import { Project, Session } from '../Wire'

class VisibleTreeData implements IDataSource {
  private listeners: DataChangeListener[] = []
  private rows: VisibleEntry[] = []
  totalCount(): number { return this.rows.length }
  getData(index: number): VisibleEntry { return this.rows[index] }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener)
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((item: DataChangeListener) => item !== listener)
  }
  replace(rows: VisibleEntry[]): void {
    this.rows = rows
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded())
  }
}
interface ProjectEntries { entries: TreeEntry[]; truncated: boolean }
interface WorkspacePath { cwd: string; directoryPath?: string; relativePath?: string }
interface ProjectFile { relativePath: string; contents: string; byteLength: number; truncated: boolean; table?: TablePreview; sourceReady?: boolean }
interface FileVisit { sourcePage:number; file: ProjectFile; preview: boolean; offset: number; line: number; chapter:number; wrap:boolean }
interface SourceEntry { projectId: string; title: string; host: string; url: string }
interface PullRequest extends SourceEntry { number: number; repository: string; state: string }
interface Issue extends SourceEntry { key: string; displayKey: string; scope: string; tracker: string }
interface SourceProblem { projectId: string; projectTitle: string; message: string }
interface SourceConnection { configured: boolean; projectIds?: string[] }
interface PullRequests { providers?: SourceConnection[]; entries: PullRequest[]; errors: SourceProblem[]; nextCursors: Record<string,string> }
interface Issues { scopes?: FilterScope[]; trackers?: SourceConnection[]; entries: Issue[]; errors: SourceProblem[]; nextCursors: Record<string,string> }
const ink = $r('app.color.ui_text')
const accent = $r('app.color.ui_accent')
const grey = $r('app.color.ui_muted')
const paper = $r('app.color.ui_canvas')
const fill = $r('app.color.ui_fill')
const amber = $r('app.color.ui_attention')

@Component
export struct Workspace {
  @Prop project: Project
  @Prop projects: Project[] = []
  @Prop aggregateSources: boolean = false
  @State allSources:boolean = false
  @State reviewProjectId:string = ''
  @Prop sourceThread: string = ''
  @Prop session: Session
  @Prop initialPath: string = ''
  backHandler: (callback: () => void) => void = () => {}
  private visits: FileVisit[] = []
  @State focusLine: number = 0
  @State chapter:number = 0
  private failedLine:number = 0
  private failedAnchor:string = ''
  private applyLineOffset:boolean = false
  private scrollViewportTop:number = 0
  @Prop initialMode: string = 'files'
  @Prop pullRequests: boolean = false
  @Prop issues: boolean = false
  onTab: (mode: string) => void = () => {}
  onExit: () => void = () => {}
  onPair: () => void = () => {}
  @State mode: string = 'files'
  private folders: Map<string,TreeEntry[]> = new Map()
  private expanded: Set<string> = new Set()
  private tree: VisibleTreeData = new VisibleTreeData()
  private truncatedFolders: Set<string> = new Set()
  private pendingFolders: Set<string> = new Set()
  private searchTimer: number = -1
  private folderEpoch: number = 0
  @State treeEmpty: boolean = false
  @State @Watch('changeFileSearch') fileQuery: string = ''
  @State failedFolder: string = ''
  @State failedFile: string = ''
  private directoryScroll: Scroller = new Scroller()
  @State wrapSource: boolean = true
  @State previewFile: boolean = false
  @State file?: ProjectFile = undefined
  @State pr: PullRequest[] = []
  @State issue: Issue[] = []
  @State cursors: Record<string,string> = {}
  @State reviewSource: string = ''
  @State picker: string = ''
  @State labels: string[] = []
  @State actor: string = ''
  private scopes: FilterScope[] = []
  private reviewBack: () => void = () => {}
  private sourceOffset: number = 0
  private treeStart: number = 0
  @State filter: string = 'open'
  @State query: string = ''
  @State busy: boolean = false
  @State error: string = ''
  @State partial: boolean = false
  @State sourceNotice: string = ''
  @State sourcePage: number = 0
  @State pageStarts: number[] = [0]
  private revision: number = 0

  setSource(contents:string):void {
    this.pageStarts=sourcePages(contents)
    this.sourcePage=0
  }

  sourceWindow(contents:string):string {
    return contents.slice(this.pageStarts[this.sourcePage],this.pageStarts[this.sourcePage+1] ?? contents.length)
  }

  private fileStartedFromLink: boolean = false

  aboutToAppear(): void {
    this.backHandler(() => this.back())
    this.allSources = this.aggregateSources && !this.initialPath && this.initialMode !== 'files'
    if (this.initialPath) {
      this.fileStartedFromLink = true
      this.follow(this.initialPath)
    }
    else this.setMode(this.initialMode)
  }
  aboutToDisappear(): void { this.revision++; this.invalidateTree() }
  invalidateTree(): void {
    clearTimeout(this.searchTimer)
    this.folderEpoch++
    this.pendingFolders.clear()
  }
  rebuildTree(): void {
    const entries: TreeEntry[] = []
    this.folders.forEach((children: TreeEntry[]) => {
      for (const child of children) entries.push(child)
    })
    this.tree.replace(visibleFileTree(entries,this.expanded,null))
    this.treeEmpty = this.tree.totalCount() === 0
  }

  knownSource(id:string):boolean {
    return !!id && (this.allSources ? this.projects.some((row:Project) => row.id === id) : id === this.project.id)
  }

  selectScope(project?:Project):void {
    this.allSources = !project
    if (project) this.project = project
    this.setMode(this.mode)
  }

  @Builder
  projectMenu() {
    Menu() {
      MenuItem({content:'全部项目'}).onClick(() => this.selectScope())
      ForEach(this.projects,(item:Project) => {
        MenuItem({content:item.title}).onClick(() => this.selectScope(item))
      },(item:Project) => item.id)
    }
  }

  setMode(mode: string): void {
    this.fileStartedFromLink = false
    this.visits = []
    this.onTab(mode)
    this.mode = mode
    this.invalidateTree()
    this.folders.clear()
    this.expanded.clear()
    this.truncatedFolders.clear()
    this.treeStart = 0
    this.tree.replace([])
    this.fileQuery = ''
    this.failedFolder = ''
    this.failedFile = ''
    this.file = undefined
    this.reviewSource = ''
    this.picker = ''
    this.labels = []
    this.actor = ''
    this.scopes = []
    this.error = ''
    this.query = ''
    this.sourceNotice = ''
    this.pr = []
    this.issue = []
    this.cursors = {}
    this.filter = 'open'
    this.partial = false
    this.revision++
    if (mode === 'files') this.readDirectory('')
    else this.readSourceList()
  }
  toggleFolder(row: VisibleEntry): void {
    if (this.fileQuery.trim()) return
    if (this.expanded.has(row.path)) this.expanded.delete(row.path)
    else {
      this.expanded.add(row.path)
      if (!this.folders.has(row.path)) this.readDirectory(row.path)
    }
    this.rebuildTree()
  }

  async readDirectory(path: string): Promise<void> {
    if (!this.project.workspaceRoot || !readablePath(path)) {
      this.error = '当前项目没有有效工作目录'
      return
    }
    if (this.pendingFolders.has(path)) return
    const epoch = this.folderEpoch
    this.pendingFolders.add(path)
    const payload: FileTreeQuery = listDirectoryInput(this.project.workspaceRoot,path)
    this.busy = true
    this.error = ''
    try {
      const result = await studioRead(this.session,'projects.listEntries',payload) as ProjectEntries
      if (epoch !== this.folderEpoch) return
      if (!Array.isArray(result.entries)) throw new Error('无效目录')
      this.folders.set(path,directoryChildren(result.entries,path))
      if (result.truncated) this.truncatedFolders.add(path)
      else this.truncatedFolders.delete(path)
      this.partial = this.truncatedFolders.size > 0
      this.rebuildTree()
    } catch (e) {
      if (epoch === this.folderEpoch) {
        this.failedFolder = path
        const reason = (e as Error).message
        this.error = reason.startsWith('读取失败：') ? reason : 'Studio 未返回有效目录'
      }
    } finally {
      if (epoch === this.folderEpoch) {
        this.pendingFolders.delete(path)
        this.busy = this.pendingFolders.size > 0
      }
    }
  }

  changeFileSearch(): void {
    if (this.mode !== 'files') return
    this.invalidateTree()
    this.error = ''
    this.failedFile = ''
    this.failedFolder = ''
    this.treeStart = 0
    const query = this.fileQuery.trim().slice(0,256)
    if (!query) {
      this.busy = false
      this.partial = this.truncatedFolders.size > 0
      this.rebuildTree()
      this.expanded.forEach((path: string) => {
        if (!this.folders.has(path)) this.readDirectory(path)
      })
      if (!this.folders.has('')) this.readDirectory('')
      return
    }
    this.busy = true
    this.searchTimer = setTimeout(() => this.findEntries(query),200)
  }
  async findEntries(query: string): Promise<void> {
    const epoch = this.folderEpoch
    const payload: FileSearchQuery = {cwd:this.project.workspaceRoot || '',query:query,limit:200}
    try {
      const result = await studioRead(this.session,'projects.searchEntries',payload) as ProjectEntries
      if (epoch !== this.folderEpoch) return
      const paths = new Set<string>(result.entries.map((row: TreeEntry) => row.path))
      this.tree.replace(visibleFileTree(result.entries,this.expanded,paths))
      this.treeEmpty = this.tree.totalCount() === 0
      this.partial = result.truncated
    } catch (e) {
      if (epoch === this.folderEpoch) {
        const reason = (e as Error).message
        this.error = reason.startsWith('读取失败：') ? reason : '未取得文件搜索结果'
        this.tree.replace([])
      }
    } finally { if (epoch === this.folderEpoch) this.busy = false }
  }
  follow(url: string): void {
    if (this.allSources && this.reviewSource) {
      const targetProject = this.projects.find((item:Project) => item.id === this.reviewProjectId)
      if (!targetProject?.workspaceRoot) { this.error = '项目目录不存在'; return }
      this.project = targetProject
    }
    const target = documentTarget(this.project.workspaceRoot || '',this.file?.relativePath || '',url)
    if (!target) { this.failedFile = ''; this.error = '链接不属于当前项目或格式无效'; return }
    if (markdownLink(target.path)) { this.openSource(target.path); return }
    this.readFile(target.path,target.line,target.anchor)
  }

  scrollDocument(y: number): void {
    const generation = this.revision
    setTimeout(() => {
      if (this.file && generation === this.revision) this.directoryScroll.scrollTo({xOffset:0,yOffset:y})
    },50)
  }

  async toggleDocument(): Promise<void> {
    const file=this.file
    if (!file || this.busy) return
    if (this.previewFile && !file.sourceReady) {
      const ticket=++this.revision
      this.error=''
      this.busy=true
      try {
        const input:WorkspacePath={cwd:this.project.workspaceRoot || '',relativePath:file.relativePath}
        const result=await studioRead(this.session,'projects.readFile',input) as ProjectFile
        if (ticket !== this.revision || file !== this.file) return
        if (result.relativePath !== file.relativePath || typeof result.contents !== 'string') throw new Error('文件不匹配')
        result.sourceReady=true
        this.setSource(result.contents)
        this.file=result
      } catch (_) {
        if (ticket===this.revision) this.error='无法读取源码，请检查文件是否为文本或重试'
        return
      } finally { if (ticket===this.revision) this.busy=false }
    }
    this.previewFile = !this.previewFile
    this.applyLineOffset=this.focusLine>0 && !this.previewFile
    this.scrollDocument(0)
  }

  async readFile(path: string, line: number = 0, anchor: string = ''): Promise<void> {
    if (!path || !this.project.workspaceRoot || !readablePath(path)) return
    const generation = ++this.revision
    const payload: WorkspacePath = {cwd:this.project.workspaceRoot,relativePath:path}
    this.busy = true
    this.error = ''
    try {
      let result: ProjectFile
      if (this.file?.relativePath === path && this.file.sourceReady) {
        result=this.file
      } else if (mediaKind(path) || documentKind(path)) {
        result = {relativePath:path,contents:'',byteLength:0,truncated:false}
      } else {
        result = await studioRead(this.session,'projects.readFile',payload) as ProjectFile
        if (this.sourceThread && result.relativePath===path && result.truncated && result.byteLength>0 &&
            result.byteLength<=FULL_THREAD_FILE_BYTES && generation===this.revision) {
          try {
            const complete=await fullThreadText(this.session,this.sourceThread,payload.cwd || '',path)
            result.contents=complete
            result.truncated=false
          } catch (_) { /* Preserve the server preview on failure. */ }
        }
        result.sourceReady=true
      }
      if (generation !== this.revision) return
      if (result.relativePath !== path || typeof result.contents !== 'string') throw new Error('文件记录不匹配')
      this.failedFile = ''
      if (this.file) {
        const offset = this.directoryScroll.currentOffset()?.yOffset || 0
        this.visits.push({sourcePage:this.sourcePage,file:this.file,preview:this.previewFile,offset:offset,line:this.focusLine,chapter:this.chapter,wrap:this.wrapSource})
        if (this.visits.length > 12) this.visits.shift()
      }
      this.chapter=0
      this.focusLine = line
      if (anchor && isMarkdownPreviewFile(path)) {
        const heading = markdownBlocks(markdownPreview(result.contents).slice(0,160000)).find((b: MarkdownBlock) =>
          b.kind === 'heading' && b.text.toLowerCase().trim().replace(/\s+/g,'-') === anchor.toLowerCase())
        if (heading) this.focusLine = heading.start+1
      }
      // ThreadFilesRouteScreen.defaultViewMode starts Markdown in source mode.
      if (isTableFile(path)) result.table = tablePreview(path,result.contents)
      this.previewFile = !!mediaKind(path) || !!documentKind(path) || (line === 0 && isTableFile(path))
      this.applyLineOffset = this.focusLine > 0
      this.setSource(result.contents)
      this.file = result
      this.scrollDocument(0)
    } catch (e) {
      if (generation === this.revision) {
        this.failedFile = path
        this.failedLine = line
        this.failedAnchor = anchor
        const reason = (e as Error).message
        this.error = reason.startsWith('读取失败：') ? reason : 'Studio 未返回文本文件。文件可能已移除或当前连接没有读取权限。'
      }
    } finally { if (generation === this.revision) this.busy = false }
  }
  async readSourceList(more: boolean = false): Promise<void> {
    const mode = this.mode
    const generation = ++this.revision
    const query: SourceQuery = listRequest(mode === 'pr',this.allSources ? '' : this.project.id,this.filter,this.query,
      this.labels,this.actor,more ? this.cursors : undefined)
    this.busy = true
    this.error = ''
    if (!more) {
      this.pr = []
      this.issue = []
      this.cursors = {}
    }
    try {
      const data = await studioRead(this.session,mode === 'pr' ? 'pullRequests.list' : 'issues.list',query)
      if (generation !== this.revision) return
      const problems = (data as Issues).errors
      const connections = mode === 'pr' ? (data as PullRequests).providers : (data as Issues).trackers
      this.sourceNotice = ''
      if (Array.isArray(connections)) {
        const connected = connections.filter((row: SourceConnection) => !row.projectIds ||
          row.projectIds.some((id:string) => this.knownSource(id)))
        if (!connected.length) {
          this.sourceNotice = mode === 'pr' ? '此项目尚未关联可查询的代码仓库' : '此项目尚未关联问题跟踪服务'
        } else if (!connected.some((row: SourceConnection) => row.configured)) {
          this.sourceNotice = mode === 'pr' ? '请先在 Studio 配置此仓库的 PR 访问' : '请先在 Studio 连接此项目的问题跟踪服务'
        }
      }
      this.cursors = (data as Issues).nextCursors ?? {}
      if (mode === 'pr') {
        const rows = (data as PullRequests).entries.filter((row: PullRequest) => this.knownSource(row.projectId))
        const prior = more ? this.pr : []
        this.pr = prior.concat(rows.filter((row: PullRequest) => !prior.some((entry: PullRequest) =>
          entry.projectId === row.projectId && entry.host === row.host && entry.repository === row.repository && entry.number === row.number)))
      } else {
        const rows = (data as Issues).entries.filter((row: Issue) => this.knownSource(row.projectId))
        if (!more) this.scopes = []
        const scopes = (data as Issues).scopes || rows.map((item:Issue): FilterScope => {
          return {projectId:item.projectId,host:item.host,scope:item.scope,tracker:item.tracker}
        })
        for (const scope of scopes) {
          if (this.knownSource(scope.projectId) && !this.scopes.some((other:FilterScope) =>
            other.projectId === scope.projectId && other.scope === scope.scope &&
            other.tracker === scope.tracker && other.host === scope.host)) {
            this.scopes.push(scope)
          }
        }
        const prior = more ? this.issue : []
        this.issue = prior.concat(rows.filter((row: Issue) => !prior.some((entry: Issue) =>
          entry.projectId === row.projectId && entry.tracker === row.tracker && entry.host === row.host &&
          entry.scope === row.scope && entry.key === row.key)))
      }
      if (problems?.length) {
        const relevant = problems.filter((entry: SourceProblem) => !entry.projectId || this.knownSource(entry.projectId))
        if (relevant.length) this.error = 'Studio 无法读取该项目的来源，请检查仓库或问题跟踪服务的连接'
      }
    } catch (e) {
      if (generation === this.revision) {
        const reason = (e as Error).message
        this.error = reason.startsWith('读取失败：') ? reason : 'Studio 没有返回有效的项目列表'
      }
    } finally { if (generation === this.revision) this.busy = false }
  }
  scopeName(id:string):string {
    if (!this.allSources) return ''
    return (this.projects.find((row:Project) => row.id === id)?.title || id) + ' · '
  }

  readSource(row: PullRequest | Issue): void {
    if (this.busy || !this.knownSource(row.projectId)) return
    this.reviewProjectId = row.projectId
    this.sourceOffset = this.directoryScroll.currentOffset()?.yOffset || 0
    this.reviewSource = JSON.stringify(row)
  }
  openFilter(kind: string): void {
    this.sourceOffset = this.directoryScroll.currentOffset()?.yOffset || 0
    this.picker = kind
  }
  leaveOverlay(): void {
    this.reviewSource = ''
    this.picker = ''
    this.reviewBack = () => {}
    const generation = this.revision
    setTimeout(() => {
      if (this.revision === generation && !this.reviewSource && !this.picker) {
        this.directoryScroll.scrollTo({xOffset:0,yOffset:this.sourceOffset})
      }
    },32)
  }
  applyFilter(values: string[]): void {
    if (this.picker === 'labels' || this.picker === 'issueLabels') this.labels = values.slice()
    else this.actor = values[0] || ''
    this.picker = ''
    this.readSourceList()
  }
  back(): void {
    if (this.reviewSource) { this.reviewBack(); return }
    if (this.picker) { this.leaveOverlay(); return }
    if (this.file && this.visits.length) {
      const previous = this.visits.pop()!
      this.revision++
      this.error = ''
      this.busy = false
      this.failedFile = ''
      this.setSource(previous.file.contents)
      this.sourcePage = previous.sourcePage
      this.file = previous.file
      this.previewFile = previous.preview
      this.focusLine = previous.line
      this.chapter = previous.chapter
      this.wrapSource = previous.wrap
      this.applyLineOffset = false
      this.scrollDocument(previous.offset)
    } else if (this.fileStartedFromLink) {
      this.onExit()
    } else if (this.file) {
      this.error = ''
      this.failedFile = ''
      this.revision++
      this.file = undefined
      this.applyLineOffset = false
      this.busy = false
    } else if (this.mode === 'files' && this.fileQuery) {
      this.fileQuery = ''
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
  documentInline(value: string, bold: boolean, size: number = 15) {
    ForEach(inlineParts(value),(part: RichPart) => {
      if (part.media) {
        DocumentMedia({session:this.session,root:this.project.workspaceRoot || '',documentPath:this.file?.relativePath || '',
          href:part.media.url || '',label:part.media.text,embedded:part.media.kind === 'embed'})
      } else if (part.spans.length === 1 && (part.spans[0].kind === 'link' || part.spans[0].kind === 'relative' ||
        part.spans[0].kind === 'path')) {
        Text(part.spans[0].text).fontColor($r('app.color.ui_link')).fontSize(size).width('100%')
          .constraintSize({minHeight:42}).id('document-link:' + part.spans[0].url)
          .onClick(() => this.follow(part.spans[0].url || ''))
      } else {
        Text() {
          ForEach(part.spans,(span: MarkdownSpan) => {
            if (span.kind === 'link' || span.kind === 'relative' || span.kind === 'path') {
              Span(span.text).fontColor($r('app.color.ui_link')).onClick(() => this.follow(span.url || ''))
            } else if (span.kind === 'code') {
              Span(span.text).fontFamily('monospace').textBackgroundStyle({color:$r('app.color.ui_inline_code'),radius:4})
            } else {
              Span(span.text).fontWeight(span.kind === 'strong' || bold ? FontWeight.Bold : FontWeight.Normal)
                .fontStyle(span.kind === 'emphasis' ? FontStyle.Italic : FontStyle.Normal)
                .decoration({type:span.kind === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None})
            }
          })
        }.fontSize(size).lineHeight(25).width('100%')
          .fontColor(ink).copyOption(CopyOptions.LocalDevice)
      }
    },(part: RichPart,index: number) => JSON.stringify([index,part,this.file?.relativePath]))
  }

  @Builder
  documentBlock(block: MarkdownBlock) {
    if (block.kind === 'rule') Divider()
    else if (block.kind === 'code') Text(block.text).fontSize(13).fontFamily('monospace').width('100%')
      .fontColor(ink).copyOption(CopyOptions.LocalDevice)
    else if (block.kind === 'quote') {
      Row({space:10}) {
        Divider().vertical(true).strokeWidth(3).color(grey)
        Column() { this.documentInline(block.text,false) }.layoutWeight(1)
      }.width('100%').constraintSize({minHeight:26})
    } else {
      Column() {
        this.documentInline(block.text,block.kind === 'heading',block.kind === 'heading' ? 20-block.level : 15)
      }.width('100%').padding({left:block.kind === 'list' ? 12*block.level : 0})
    }
  }

  @Builder
  tableBlocks(table: TablePreview) {
    if (!table.rows.length) Text('空表格').fontColor(grey)
    if (table.truncated) Text('表格已截断，最多显示 100 行、30 列，每格 2000 字符').fontSize(13).fontColor(amber)
    Scroll() {
      Column() {
        ForEach(table.rows,(row: string[],index: number) => {
          Row() {
            ForEach(row,(cell: string,col: number) => {
              Text(cell).width(148).padding(8).fontSize(13).fontColor(ink)
                .fontWeight(index === 0 ? FontWeight.Bold : FontWeight.Regular).copyOption(CopyOptions.LocalDevice)
            },(cell: string,col: number) => String(col) + ':' + cell)
          }.alignItems(VerticalAlign.Top).backgroundColor(index === 0 ? fill : Color.Transparent)
          Divider()
        },(row: string[],index: number) => String(index) + JSON.stringify(row))
      }.alignItems(HorizontalAlign.Start)
    }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
  }
  @Builder
  textBlocks(source: string) {
    ForEach(displayBlocks(source.slice(0,160000)),(group: MarkdownBlock[]) => {
      if (group[0].kind === 'table') {
        Scroll() {
          Column() {
            ForEach(group,(row: MarkdownBlock) => {
              Row({space:12}) {
                ForEach(row.cells || [],(cell: string,col: number) => {
                  Column() {
                    this.documentInline(cell,row.level === 1)
                  }.layoutWeight(row.columnWeights?.[col] || 1).alignItems(HorizontalAlign.Start)
                },(cell: string,col: number) => String(col) + ':' + cell)
              }.alignItems(VerticalAlign.Top).width('100%').padding({top:8,bottom:8})
              Divider()
            },(row: MarkdownBlock) => String(row.start))
          }.width('100%').constraintSize({minWidth:(group[0].cells?.length || 1) * 112})
        }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
      } else {
        this.documentBlock(group[0])
      }
    },(group: MarkdownBlock[]) => JSON.stringify([this.file?.relativePath,group]))
    if (source.length > 160000) Text('本页内容已截断').fontColor(amber).fontSize(13)
  }
  @Builder
  workspaceMode(mode: string,label: string) {
    Button(label,{type:ButtonType.Normal}).height(34).layoutWeight(1).borderRadius(17)
      .padding({left:8,right:8}).id('workspace-tab-' + mode).fontSize(13)
      .fontWeight(this.mode === mode ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.mode === mode ? accent : grey)
      .backgroundColor(this.mode === mode ? $r('app.color.ui_selected') : Color.Transparent)
      .onClick(() => { if (this.mode !== mode) this.setMode(mode) })
  }

  build() {
    if (this.reviewSource) {
      ReviewPanel({session:this.session,projectId:this.reviewProjectId,source:this.reviewSource,
        close:() => this.leaveOverlay(),backHandler:(callback:() => void) => { this.reviewBack = callback },
        renderBody:(text:string) => { this.textBlocks(text) },openSource:(url:string) => this.openSource(url)})
    } else if (this.picker) {
      ReviewFilters({session:this.session,projectId:this.allSources ? '' : this.project.id,kind:this.picker,scopes:this.scopes,
        initial:this.picker === 'labels' || this.picker === 'issueLabels' ? this.labels : (this.actor ? [this.actor] : []),
        cancel:() => this.leaveOverlay(),apply:(values:string[]) => this.applyFilter(values)})
    } else {
      this.workspaceBody()
    }
  }

  @Builder
  sourceBody(contents:string, wrap:boolean) {
    if (this.focusLine>0 && sourceFragments(contents,this.focusLine).length===3) {
      Column({space:0}) {
        if (this.focusLine>1) {
          Text(sourceFragments(contents,this.focusLine)[0]).fontSize(13).fontFamily('monospace').fontColor(ink)
            .width(wrap ? '100%' : 'auto').copyOption(CopyOptions.LocalDevice)
        }
        Text('第 ' + this.focusLine + ' 行  ·  ' + sourceFragments(contents,this.focusLine)[1])
          .id('workspace-highlighted-line').fontSize(13).fontFamily('monospace').fontColor(accent)
          .backgroundColor(fill).width(wrap ? '100%' : 'auto').copyOption(CopyOptions.LocalDevice)
          .onAreaChange((old:Area,area:Area) => {
            if (!this.applyLineOffset || !this.file || this.previewFile) return
            const local=Number(area.position.y)
            const visible=Number(area.globalPosition.y)-this.scrollViewportTop
            const previous=this.directoryScroll.currentOffset()?.yOffset || 0
            const y=this.scrollViewportTop>0 && Number.isFinite(visible) ? visible+previous : local
            if (!Number.isFinite(y)) return
            this.applyLineOffset=false
            this.scrollDocument(Math.max(0,y-48))
          })
        Text(sourceFragments(contents,this.focusLine)[2]).fontSize(13).fontFamily('monospace').fontColor(ink)
          .width(wrap ? '100%' : 'auto').copyOption(CopyOptions.LocalDevice)
      }.alignItems(HorizontalAlign.Start)
    } else {
      if (this.focusLine>0) { Text('行号超出预览范围').fontColor(amber) }
      if (wrap && this.file) {
        Text(contents.slice(0,160000)).width('100%').fontFamily('monospace').fontSize(13)
          .fontColor(ink).copyOption(CopyOptions.LocalDevice)
      } else {
        Text(contents.slice(0,160000)).fontFamily('monospace').fontSize(13)
          .fontColor(ink).copyOption(CopyOptions.LocalDevice)
      }
    }
  }

  @Builder
  workspaceBody() {
    Column() {
      Row({space:8}) {
        Button('‹',{type:ButtonType.Normal}).height(48).width(48).padding(0).fontSize(24).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText('返回').onClick(() => this.back())
        Text(this.file ? this.file.relativePath.split('/').pop() : this.allSources ? '全部项目' : this.project.title)
          .fontSize(20).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
          .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis})
        if (this.aggregateSources && !this.file && this.mode !== 'files') {
          Button('选择项目').id('source-project-picker').enabled(!this.busy).bindMenu(this.projectMenu())
        }
        if (this.file && (isMarkdownPreviewFile(this.file.relativePath) || isTableFile(this.file.relativePath) || mediaKind(this.file.relativePath) === 'image' || ['html','pdf'].includes(documentKind(this.file.relativePath)))) {
          Button(this.previewFile ? '源码' : (isTableFile(this.file.relativePath) ? '表格' : '预览'),{type:ButtonType.Normal}).id('file-toggle-view')
            .height(44).padding({left:10,right:10}).fontSize(14).fontColor(accent).backgroundColor(Color.Transparent)
            .enabled(!this.busy).onClick(() => { this.toggleDocument() })
        }
      }.width('100%').padding(12)
      if (!this.file) {
        Column() {
        Row() {
          if (!this.allSources && this.project.workspaceRoot) { this.workspaceMode('files','文件') }
          if (this.pullRequests) this.workspaceMode('pr','PR')
          if (this.issues) this.workspaceMode('issues','问题')
        }.width('100%').height(40).padding(3).borderRadius(20).backgroundColor(fill)
          .id('workspace-mode-track')
        }.width('100%').padding({left:12,right:12,bottom:10})
      }
      if (this.error) {
        Row() {
          Text(this.error).layoutWeight(1).fontColor(amber).fontSize(13)
          if (this.error.includes('filesystem:read')) {
            Button('更新连接').height(40).fontColor(accent).backgroundColor(fill).onClick(() => this.onPair())
          }
          if (this.file && !this.failedFile) {
            Button('关闭').height(40).onClick(() => { this.error = '' })
          } else Button('重试').height(40).fontColor(accent).backgroundColor(fill).enabled(!this.busy)
            .onClick(() => {
              if (this.mode === 'files') {
                if (this.failedFile) this.readFile(this.failedFile,this.failedLine,this.failedAnchor)
                else if (this.fileQuery.trim()) this.changeFileSearch()
                else this.readDirectory(this.failedFolder)
              }
              else this.readSourceList()
            })
        }.width('100%').padding(12)
      }
      if (this.busy) LoadingProgress().width(25).height(25).color(accent)
      if (this.mode !== 'files') {
        Row({space:6}) {
          Column() {
            SearchField({hint:this.allSources ? '搜索全部项目' : '搜索当前项目',query:$query,fieldId:'workspace-search',onSubmit:() => this.readSourceList()})
          }.layoutWeight(1)
          Select([{value:'打开'},{value:'关闭'},{value:'全部'}]).value(this.filter === 'open' ? '打开' : this.filter === 'closed' ? '关闭' : '全部').selected(this.filter === 'open' ? 0 : this.filter === 'closed' ? 1 : 2)
            .onSelect((index: number) => { this.filter = ['open','closed','all'][index]; this.readSourceList() })
          Button('搜索').fontColor(accent).backgroundColor(fill).onClick(() => this.readSourceList())
        }.width('100%').padding({left:12,right:12})
        Row({space:6}) {
          Button(this.labels.length ? '标签 · ' + this.labels.join('、') : '标签',{type:ButtonType.Normal})
            .layoutWeight(1).fontColor(accent).backgroundColor(fill).enabled(!this.busy)
            .onClick(() => this.openFilter(this.mode === 'pr' ? 'labels' : 'issueLabels'))
          Button(this.actor || (this.mode === 'pr' ? '作者' : '负责人'),{type:ButtonType.Normal})
            .layoutWeight(1).fontColor(accent).backgroundColor(fill).enabled(!this.busy)
            .onClick(() => this.openFilter(this.mode === 'pr' ? 'authors' : 'assignee'))
          if (this.labels.length || this.actor) {
            Button('清空').fontColor(accent).backgroundColor(fill)
              .onClick(() => { this.labels = []; this.actor = ''; this.readSourceList() })
          }
        }.padding({left:12,right:12,top:6}).width('100%')
      }
      if (this.mode === 'files' && !this.file) {
        Column() {
          SearchField({hint:'搜索文件',query:$fileQuery,fieldId:'file-search'})
        }.padding({left:12,right:12}).width('100%')
        if (this.partial) Text('Studio 仅返回部分结果').fontSize(13).fontColor(amber)
        if (this.treeEmpty && !this.busy && !this.error) {
          Text(this.fileQuery.trim() ? '未找到匹配文件' : '此目录为空').fontSize(14).fontColor(grey)
        }
        List({initialIndex:Math.max(0,Math.min(this.treeStart,this.tree.totalCount()-1))}) {
          LazyForEach(this.tree,(item: VisibleEntry) => {
            ListItem() {
              Row({space:8}) {
                Text(item.kind === 'file' ? '▫' : item.expanded ? '⌄' : '›').fontSize(18).fontColor(grey)
                Text(item.name).fontSize(15).fontColor(item.ignored ? grey : ink).maxLines(1)
                  .textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
              }.width('100%').height(48).borderRadius(12).padding({left:8+item.depth*18,right:8})
                .id('file:' + item.path).accessibilityText(item.path)
                .enabled(!this.busy && (item.kind === 'file' || !this.fileQuery.trim()))
                .onClick(() => { if (item.kind === 'directory') this.toggleFolder(item); else this.readFile(item.path) })
            }
          },(item: VisibleEntry) => JSON.stringify([item.path,item.kind,item.expanded,item.ignored]))
        }.width('100%').layoutWeight(1).padding({left:8,right:8}).cachedCount(4)
          .onScrollIndex((start:number) => { if (!this.file && start >= 0) this.treeStart = start })
      } else {
      Scroll(this.directoryScroll) {
        Column({space:6}) {
          if (this.file) {
            Text(this.file.relativePath).fontSize(16).fontWeight(FontWeight.Bold).fontColor(ink)
            if (this.file.truncated) Text('Studio 返回了文件预览').fontSize(13).fontColor(amber)
            if (this.previewFile && mediaKind(this.file.relativePath)) {
              DocumentMedia({session:this.session,root:this.project.workspaceRoot || '',documentPath:'',
                href:this.file.relativePath,label:this.file.relativePath,embedded:true,literalFile:true})
            } else if (this.previewFile && documentKind(this.file.relativePath)) {
              ForEach([this.file.relativePath],(path:string) => {
                  BookReader({session:this.session,root:this.project.workspaceRoot || '',path:path,kind:documentKind(path),
                    chapter:this.chapter,onChapter:(index:number) => { this.chapter=index }})
              },(path:string) => path)
            } else if (this.previewFile && isMarkdownPreviewFile(this.file.relativePath)) this.textBlocks(markdownPreview(this.file.contents))
            else if (this.previewFile && this.file.table) this.tableBlocks(this.file.table)
            else {
              Flex({wrap:FlexWrap.Wrap}) {
                Button(this.wrapSource ? '关闭自动换行' : '自动换行').id('file-wrap')
                  .height(44).fontSize(13).fontColor(accent).backgroundColor(Color.Transparent)
                  .onClick(() => { this.wrapSource = !this.wrapSource })
                Button(this.file.truncated ? '复制已加载部分' : '复制全文')
                  .id('file-copy-source').height(44).fontSize(13).fontColor(accent).backgroundColor(Color.Transparent)
                  .enabled(this.file.contents.length > 0)
                  .onClick(() => {
                    const text = this.file?.contents
                    if (!text) return
                    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,text)
                    pasteboard.getSystemPasteboard().setData(data)
                      .then(() => { this.getUIContext().getPromptAction().showToast({message:'已复制'}) })
                      .catch(() => { this.getUIContext().getPromptAction().showToast({message:'复制失败'}) })
                  })
              }.width('100%')
              if (this.pageStarts.length > 1) {
                Row({space:10}) {
                  Button('上一页').enabled(this.sourcePage>0).onClick(() => { this.sourcePage--; this.scrollDocument(0) })
                  Text(String(this.sourcePage+1)+' / '+this.pageStarts.length).fontColor(ink)
                  Button('下一页').enabled(this.sourcePage+1<this.pageStarts.length)
                    .onClick(() => { this.sourcePage++; this.scrollDocument(0) })
                }
              }
              if (this.wrapSource) {
                this.sourceBody(this.sourceWindow(this.file.contents),true)
              } else {
                Scroll() {
                  this.sourceBody(this.sourceWindow(this.file.contents),false)
                }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
              }
              if (this.pageStarts.length > 1) Text('可在源码顶部切换页码').fontColor(amber)
            }
          } else {
            if (this.mode === 'pr') {
              ForEach(this.pr,(pr: PullRequest) => {
                this.entry('#' + pr.number + ' · ' + pr.title,this.scopeName(pr.projectId) + pr.repository + ' · ' + pr.state,() => this.readSource(pr))
              },(pr: PullRequest) => JSON.stringify([pr.projectId,pr.host,pr.repository,pr.number]))
            } else {
              ForEach(this.issue,(issue: Issue) => {
                this.entry(issue.displayKey + ' · ' + issue.title,this.scopeName(issue.projectId) + issue.scope,() => this.readSource(issue))
              },(issue: Issue) => JSON.stringify([issue.projectId,issue.tracker,issue.host,issue.scope,issue.key]))
            }
            if (!(this.mode === 'pr' ? this.pr.length : this.issue.length) && !this.busy && !this.error) {
              Text(this.sourceNotice || (this.query.trim() || this.filter !== 'open' ? '当前条件没有匹配结果' :
                (this.mode === 'pr' ? '此项目暂无开放的 PR' : '此项目暂无开放的问题'))).fontColor(grey).fontSize(14)
            }
            if (Object.keys(this.cursors).length) {
              Button('更多结果').fontColor(accent).backgroundColor(fill).enabled(!this.busy)
                .onClick(() => this.readSourceList(true))
            }
          }
        }.width('100%').constraintSize({maxWidth:780}).padding(12).alignItems(HorizontalAlign.Start)
      }.onAreaChange((old:Area,area:Area) => { this.scrollViewportTop=Number(area.globalPosition.y) }).width('100%').layoutWeight(1).align(Alignment.Top)
      }
    }.width('100%').height('100%').backgroundColor(paper)
  }
}
