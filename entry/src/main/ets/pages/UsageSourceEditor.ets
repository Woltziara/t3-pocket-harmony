import { UsageSourceForm, sourceForm, usageSourceChange, removedSource } from '../UsageSource'
import { Session } from '../Wire'
import { sessionPermissions, studioRead, taskWrite } from '../Studio'

interface EmptyQuery {}
const ink=$r('app.color.ui_text')
const grey=$r('app.color.ui_muted')
const danger=$r('app.color.ui_accent')

@Component
export struct UsageSourceEditor {
  @Prop @Watch('load') session:Session
  @Prop @Watch('load') source:string
  @State initial?:UsageSourceForm=undefined
  @State label:string=''
  @State usingSource:boolean=false
  @State busy:boolean=false
  @State notice:string=''
  private revision:number=0
  done:(removed:boolean) => void = () => {}

  aboutToAppear():void { this.load() }
  aboutToDisappear():void { this.revision++ }

  async load():Promise<void> {
    const rev=++this.revision
    this.initial=undefined; this.notice=''; this.busy=true
    const session=this.session
    const env=session.environmentId || ''
    try {
      const scopes=await sessionPermissions(session)
      const query:EmptyQuery={}
      if (rev!==this.revision) return
      const input=await studioRead(session,'server.getConfig',query)
      if (rev!==this.revision) return
      const row=sourceForm(input,env,this.source,scopes)
      this.label=row.label
      this.usingSource=row.enabled
      this.initial=row
      if (!row.writable) this.notice='当前来源为只读'
    } catch(e) {
      if (rev===this.revision) this.notice='当前连接没有可编辑的来源配置，仍可查看已同步限额'
    } finally { if (rev===this.revision) this.busy=false }
  }

  confirm(remove:boolean):void {
    const generation=this.revision
    this.getUIContext().showAlertDialog({
      title:remove?'移除此用量来源？':'保存此用量来源？',
      message:remove?'当前 Studio 将移除此来源及其连接信息。':'仅更新当前 Studio 的显示名称和启用状态。',
      primaryButton:{value:'返回',action:()=>{}},
      secondaryButton:{value:remove?'确认移除':'保存',action:()=>{
        if (generation===this.revision) this.save(remove)
      }}
    })
  }

  async save(remove:boolean):Promise<void> {
    if (!this.initial?.writable || this.busy) return
    const revision=++this.revision
    const session=this.session
    const env=session.environmentId || ''
    const query:EmptyQuery={}
    this.busy=true
    let sent=false
    try {
      const scopes=await sessionPermissions(session)
      const latest=await studioRead(session,'server.getConfig',query)
      if (this.revision!==revision || this.session.environmentId!==env || !this.initial) return
      const input=usageSourceChange(latest,env,this.source,scopes,this.initial,this.label,this.usingSource,remove)
      sent=true
      await taskWrite(session,'server.updateSettings',input)
      if (revision!==this.revision) return
      const after=await studioRead(session,'server.getConfig',query)
      if (revision!==this.revision) return
      if (remove) {
        if (!removedSource(after,env,this.source)) throw new Error('未移除')
        this.done(true)
      } else {
        const fresh=sourceForm(after,env,this.source,scopes)
        if (fresh.label!==this.label.trim() || fresh.enabled!==this.usingSource) throw new Error('未更新')
        this.initial=fresh
        this.notice='已保存'
        this.done(false)
      }
    } catch(e) {
      if (revision!==this.revision) return
      this.notice=sent ? '更改尚未确认，请刷新后核对' : '权限、配对或来源已变化，请刷新'
      this.initial=undefined
    } finally { if (revision===this.revision) this.busy=false }
  }

  build() {
    Column({space:8}) {
      if (this.busy) LoadingProgress().width(30).height(30)
      if (this.notice) Text(this.notice).fontColor(grey).fontSize(13)
      if (this.initial) {
        Row() {
          Text('启用来源').fontColor(ink).layoutWeight(1)
          Toggle({type:ToggleType.Switch,isOn:this.usingSource}).enabled(this.initial.writable && !this.busy)
            .onChange((val:boolean)=>{this.usingSource=val})
        }.width('100%')
        TextInput({text:this.label,placeholder:'显示名称'}).enabled(this.initial.writable && !this.busy)
          .maxLength(80).onChange((value:string)=>{this.label=value})
        if (this.initial.writable) {
          Row({space:12}) {
            Button('保存').enabled(!this.busy && (this.initial.label!==this.label.trim() || this.initial.enabled!==this.usingSource))
              .onClick(()=>this.confirm(false))
            Button('移除来源').fontColor(danger).backgroundColor(Color.Transparent)
              .enabled(!this.busy).onClick(()=>this.confirm(true))
          }.width('100%')
        }
      } else if (!this.busy) Button('刷新来源').onClick(()=>this.load())
    }.width('100%').alignItems(HorizontalAlign.Start).id('usage-source-preferences')
  }
}
