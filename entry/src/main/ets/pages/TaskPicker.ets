import { Project } from '../Wire'
import { SearchField } from './SearchField'
import { TaskStudio, taskProjects, taskStudioName } from './TaskSelection'

const ink = $r('app.color.ui_text')
const muted = $r('app.color.ui_muted')
const accent = $r('app.color.ui_accent')

@Component
export struct TaskPicker {
  @Prop projects: Project[] = []
  @Prop selectedId: string = ''
  @Prop studios: TaskStudio[] = []
  @Prop studioKey: string = ''
  @Prop disabled: boolean = false
  @Prop pinned: string[] = []
  @Prop error: string = ''
  onPair: () => void = () => {}
  onPin: (key:string) => void = () => {}
  @State query: string = ''
  onChoose: (id: string) => void = () => {}
  onExit: () => void = () => {}
  onAdd: () => void = () => {}
  onSwitch: (key: string) => void = () => {}
  onFiles: (id: string) => void = () => {}

  @Builder
  projectRow(project: Project) {
    Row({ space: 8 }) {
      Column({ space: 4 }) {
        Text((project.id === this.selectedId ? '✓  ' : '') + project.title)
          .fontColor(project.id === this.selectedId ? accent : ink).fontSize(16).fontWeight(FontWeight.Medium)
        if (project.workspaceRoot) {
          Text(project.workspaceRoot).fontSize(13).fontColor(muted).wordBreak(WordBreak.BREAK_ALL)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1).constraintSize({ minHeight: 48 })
        .justifyContent(FlexAlign.Center).enabled(!this.disabled)
        .onClick(() => this.onChoose(project.id))
      if (project.workspaceRoot) {
        Button('文件').height(44).fontColor(accent).backgroundColor(Color.Transparent)
          .accessibilityText('查看项目文件 ' + project.title).enabled(!this.disabled)
          .onClick(() => this.onFiles(project.id))
      }
    }.width('100%').padding(10).borderRadius(12)
      .backgroundColor(project.id === this.selectedId ? $r('app.color.ui_selected') : $r('app.color.ui_fill'))
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Button('‹').fontSize(26).width(44).height(44).backgroundColor(Color.Transparent)
          .fontColor(ink).accessibilityText('返回新建会话').onClick(() => this.onExit())
        Text('选择项目').fontSize(20).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
        Button('添加项目').height(44).fontColor(accent).backgroundColor(Color.Transparent)
          .enabled(!this.disabled).onClick(() => this.onAdd())
      }.width('100%')
      if (this.error) { Text(this.error).fontColor(muted).width('100%') }
      SearchField({ query: $query, hint: '搜索项目名称或路径', fieldId: 'taskProjectQuery' })
      List({ space: 8 }) {
        ListItem() {
          Button('＋ 新连接 · 扫码或粘贴配对链接').height(44).width('100%').fontColor(accent)
            .backgroundColor(Color.Transparent).enabled(!this.disabled).onClick(() => this.onPair())
        }
        ForEach(this.studios.filter((row:TaskStudio) => this.pinned.includes(row.key))
          .concat(this.studios.filter((row:TaskStudio) => !this.pinned.includes(row.key))), (studio: TaskStudio) => {
          ListItem() {
            Row() {
              Button((studio.key === this.studioKey ? '当前 · ' : '切换至 ') + taskStudioName(this.studios,studio))
              .layoutWeight(1).height(44).fontSize(14).backgroundColor(Color.Transparent).fontColor(accent)
              .enabled(!this.disabled && studio.key !== this.studioKey).onClick(() => this.onSwitch(studio.key))
              Button(this.pinned.includes(studio.key) ? '取消置顶' : '置顶').height(44).fontSize(13)
                .fontColor(accent).backgroundColor(Color.Transparent).enabled(!this.disabled)
                .onClick(() => this.onPin(studio.key))
            }.width('100%')
          }
        }, (studio: TaskStudio) => studio.key + studio.origin + this.studioKey + this.pinned.includes(studio.key))
        if (!taskProjects(this.projects,this.query).length) {
          ListItem() {
            Text(this.query.trim() ? '未找到匹配的项目' : '请先添加项目').fontSize(15).fontColor(muted).padding(16)
          }
        }
        ForEach(taskProjects(this.projects,this.query), (project: Project) => {
          ListItem() { this.projectRow(project) }
        }, (project: Project) => JSON.stringify([project.id,project.title,project.workspaceRoot]))
      }.width('100%').layoutWeight(1)
    }.padding({ left:16, right:16, top:8 }).width('100%').layoutWeight(1)
  }
}
