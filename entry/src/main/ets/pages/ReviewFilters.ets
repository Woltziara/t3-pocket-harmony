import { Session } from '../Wire'
import { studioRead } from '../Studio'
import { ReviewItem, FilterScope, mergeOptions, toggleFilter } from './ReviewData'

interface OptionQuery { projectId?: string; kind: string; query?: string }
interface OptionData { labels: ReviewItem[]; authors?: ReviewItem[]; assignees?: ReviewItem[]; truncated: boolean }

@Component
export struct ReviewFilters {
  @Prop session: Session
  @Prop projectId: string
  @Prop kind: string
  @Prop scopes: FilterScope[] = []
  @Prop initial: string[] = []
  apply: (values:string[]) => void = () => {}
  cancel: () => void = () => {}
  @State query: string = ''
  @State options: string[] = []
  @State selected: string[] = []
  @State error: string = ''
  @State busy: boolean = false
  @State partial: boolean = false
  private revision: number = 0
  private timer: number = -1

  aboutToAppear(): void {
    this.selected = this.initial.slice()
    this.search()
  }
  aboutToDisappear(): void {
    this.revision++
    clearTimeout(this.timer)
  }

  changed(value: string): void {
    this.query = value
    this.revision++
    this.options = []
    this.error = ''
    this.busy = true
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.search(),300)
  }

  async search(): Promise<void> {
    clearTimeout(this.timer)
    const generation = ++this.revision
    const query = this.query.trim()
    const people = !this.isLabel()
    let names: string[] = []
    let partial = false
    let failures = 0
    this.busy = true
    this.error = ''
    try {
      if (this.kind === 'labels' || this.kind === 'authors') {
        const request: OptionQuery = {kind:this.kind,query:query || undefined}
        if (this.projectId) request.projectId = this.projectId
        const page = await studioRead(this.session,'pullRequests.filterOptions',request) as OptionData
        names = mergeOptions([],people ? page.authors || [] : page.labels,people)
        partial = page.truncated
      } else {
        for (const scope of this.scopes) {
          if (generation !== this.revision) return
          const input: FilterScope = {projectId:scope.projectId,host:scope.host,scope:scope.scope,
            tracker:scope.tracker,query:people && query ? query : undefined}
          try {
            const page = await studioRead(this.session,'issues.candidates',input) as OptionData
            names = mergeOptions(names,people ? page.assignees || [] : page.labels,people)
            partial = partial || page.truncated
          } catch { failures++ }
        }
      }
      if (generation !== this.revision) return
      this.options = names
      this.partial = partial
      if (failures) this.error = failures + ' 个问题范围读取失败'
    } catch (err) {
      if (generation === this.revision) this.error = (err as Error).message || '读取候选项失败'
    } finally { if (generation === this.revision) this.busy = false }
  }

  isLabel(): boolean { return this.kind === 'labels' || this.kind === 'issueLabels' }

  choose(value: string): void {
    const next = toggleFilter(this.selected,value,this.isLabel(),this.kind === 'labels' ? 10 : 20)
    if (next === this.selected) { this.error = '已达标签选择上限'; return }
    if (this.isLabel()) this.selected = next
    else this.apply(next)
  }

  build() {
    Column({space:10}) {
      Row() {
        Button('返回').onClick(() => this.cancel())
        Text(this.isLabel() ? '标签' : this.kind === 'authors' ? '作者' : '负责人')
          .layoutWeight(1).textAlign(TextAlign.Center).fontColor($r('app.color.ui_text')).fontSize(18)
        Button('应用').onClick(() => this.apply(this.selected))
      }.width('100%')
      TextInput({placeholder:'搜索',text:this.query}).maxLength(100)
        .onChange((v:string) => this.changed(v)).onSubmit(() => this.search())
      if (this.selected.length) {
        Text('已选 · ' + this.selected.join('、')).fontColor($r('app.color.ui_muted'))
        Button('清空选择').onClick(() => { this.selected = [] })
      }
      if (this.busy) { LoadingProgress().width(26).height(26) }
      if (this.error) {
        Text(this.error).fontColor($r('app.color.ui_attention'))
        Button('重试').onClick(() => this.search())
      }
      if (this.partial) { Text('结果未完整返回，请缩小搜索范围').fontColor($r('app.color.ui_muted')) }
      List() {
        ForEach(this.options.filter((name:string) => name.toLowerCase().includes(this.query.trim().toLowerCase())),
          (name:string) => {
            ListItem() {
              Text((this.selected.includes(name) ? '✓ ' : '') + name).width('100%').padding(12)
                .fontColor(this.selected.includes(name) ? $r('app.color.ui_accent') : $r('app.color.ui_text'))
                .onClick(() => this.choose(name))
            }
          },(name:string) => name)
      }.layoutWeight(1).width('100%')
      if (!this.options.length && !this.busy && !this.error) {
        Text(this.scopes.length || this.kind === 'authors' || this.kind === 'labels' ? '没有匹配项' : '项目没有可读取的问题范围')
          .fontColor($r('app.color.ui_muted'))
      }
    }.padding(12).width('100%').height('100%').backgroundColor($r('app.color.ui_canvas'))
  }
}
