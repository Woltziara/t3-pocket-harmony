import { sessionPermissions } from '../Studio'
import { Session } from '../Wire'

const scopeNames: Record<string,string> = {
  'orchestration:read':'查看会话',
  'orchestration:operate':'操作会话',
  'settings:write':'修改设置',
  'providers:manage':'管理提供商',
  'environment:maintain':'维护环境',
  'preview:operate':'操作预览',
  'diagnostics:read':'诊断与用量',
  'terminal:read':'查看终端',
  'terminal:operate':'操作终端',
  'source-control:write':'修改源码管理',
  'filesystem:read':'读取文件',
  'filesystem:write':'写入文件',
  'access:read':'查看授权',
  'access:write':'修改授权',
  'relay:read':'查看中继',
  'relay:write':'使用中继',
  'relay:configure':'配置中继'
}

@Component
export struct PermissionTable {
  @Prop @Watch('readScopes') session: Session
  @Prop title: string
  @State granted: string[] = []
  @State status: string = ''
  private revision: number = 0

  aboutToAppear(): void { this.readScopes() }
  aboutToDisappear(): void { this.revision++ }

  async readScopes(): Promise<void> {
    const request = ++this.revision
    this.granted = []
    this.status = '正在读取当前配对权限…'
    try {
      const scopes = await sessionPermissions(this.session)
      if (request !== this.revision) return
      this.granted = scopes
      this.status = ''
    } catch (err) {
      if (request === this.revision) this.status = '暂时无法读取权限，请检查 Studio 连接'
    }
  }

  build() {
    Column({space:6}) {
      Text(this.title).fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.ui_text'))
      if (this.status) {
        Text(this.status).fontColor($r('app.color.ui_muted'))
      } else {
        ForEach(Object.keys(scopeNames), (scope: string) => {
          Row({space:8}) {
            Text(scopeNames[scope]).fontSize(15).fontColor($r('app.color.ui_text')).layoutWeight(1)
            Text(this.granted.includes(scope) ? '已授权' : '未授权').fontSize(14)
              .fontColor(this.granted.includes(scope) ? $r('app.color.ui_accent') : $r('app.color.ui_muted'))
          }.width('100%').constraintSize({minHeight:44}).id('scope-' + scope)
        }, (scope: string) => scope)
      }
      Button('重新读取').onClick(() => { this.readScopes() })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
