import { scanBarcode } from '@kit.ScanKit'
import { directPair, editPair, pairFields, pairOrigin } from './PairInput'

const ink=$r('app.color.ui_text')
const muted=$r('app.color.ui_muted')
const accent=$r('app.color.ui_accent')
const fill=$r('app.color.ui_fill')

@Component
export struct PairWelcome {
  @Prop adding:boolean = false
  @Prop updating:boolean = false
  @Prop busy:boolean = false
  @Prop error:string = ''
  onSubmitLink:(link:string) => void = () => {}
  onEdit:() => void = () => {}
  onCancel:() => void = () => {}
  @State address:string = ''
  @State code:string = ''
  @State manual:boolean = false
  @State scanning:boolean = false
  @State scanError:string = ''
  private disposed:boolean = false

  aboutToAppear():void { this.disposed=false }
  aboutToDisappear():void {
    this.disposed=true
    this.address=''
    this.code=''
  }

  update(value:string,asCode:boolean):void {
    if (this.busy || this.scanning) return
    const next=editPair(this.address,this.code,value,asCode)
    this.scanError=''
    this.onEdit()
    this.address=next.address
    this.code=next.code
    if (pairFields(value)) this.getUIContext().getFocusController().clearFocus()
  }

  async scan():Promise<void> {
    if (this.busy || this.scanning) return
    this.scanning=true
    this.scanError=''
    this.onEdit()
    try {
      const result=await scanBarcode.startScanForResult(this.getUIContext().getHostContext()!,{enableMultiMode:false})
      if (this.disposed) return
      const fields=pairFields(result.originalValue)
      if (!fields) {
        this.scanError='未识别 Studio 配对码，请重新扫码或粘贴链接'
        return
      }
      this.address=fields.address
      this.code=fields.code
      this.getUIContext().getFocusController().clearFocus()
    } catch (_) {
      if (!this.disposed) this.scanError='未完成扫码，请重试或粘贴链接。如相机不可用，请检查相机权限。'
    } finally {
      if (!this.disposed) this.scanning=false
    }
  }

  submit():void {
    const link=directPair(this.address,this.code)
    if (!link || this.busy || this.scanning) return
    this.getUIContext().getFocusController().clearFocus()
    this.onSubmitLink(link)
  }

  build() {
    Column({space:14}) {
      Image($r('app.media.foreground')).width(56).height(56).backgroundColor(ink).borderRadius(15)
      Text(this.adding?'添加 Studio':this.updating?'更新 Studio 连接':'欢迎使用 T3 Pocket')
        .fontSize(26).fontWeight(FontWeight.Bold).fontColor(ink)
      Text('在 Mac 上打开「配对手机.command」，生成 cpolar 配对码。')
        .fontSize(15).lineHeight(22).fontColor(muted).textAlign(TextAlign.Center)
      Button(this.scanning?'正在扫码…':'扫描配对码').id('studio-scan').height(48).width('100%')
        .backgroundColor(accent).fontColor($r('app.color.ui_on_accent')).enabled(!this.busy && !this.scanning)
        .onClick(() => { this.scan() })
      if (this.manual) {
        TextInput({placeholder:'Studio HTTPS 地址',text:this.address}).height(48)
          .type(InputType.Password).showPasswordIcon(false)
          .backgroundColor(fill).fontColor(ink).id('studio-address').enabled(!this.busy && !this.scanning)
          .onChange((text:string) => { this.update(text,false) })
      }
      TextInput({placeholder:this.manual?'配对码':'或粘贴 HTTPS 配对链接',text:this.code})
        .type(InputType.Password).showPasswordIcon(false).height(48).enterKeyType(EnterKeyType.Done)
        .fontColor(ink).backgroundColor(fill).id('studio-code').enabled(!this.busy && !this.scanning)
        .onChange((text:string) => { this.update(text,true) })
        .onSubmit(() => { this.getUIContext().getFocusController().clearFocus() })
      if (this.address || this.code) {
        Text(pairOrigin(this.address) || (this.manual?'请填写有效的 HTTPS 地址':'请粘贴完整的 HTTPS 配对链接'))
          .fontColor(ink).fontSize(15).fontWeight(FontWeight.Medium).width('100%')
        if (directPair(this.address,this.code)) {
          Text('请确认地址与 Mac 上显示的一致。配对码 5 分钟内有效，只能使用一次。')
            .fontColor(muted).fontSize(13).lineHeight(19)
          Button(this.busy?'正在连接…':'确认连接').width('100%').height(46).id('studio-confirm')
            .backgroundColor(accent).fontColor($r('app.color.ui_on_accent'))
            .enabled(!this.busy && !this.scanning).onClick(() => { this.submit() })
        } else if (this.manual && this.code) {
          Text('请核对 Studio 地址和配对码').fontColor(muted).fontSize(13)
        }
      }
      if (this.scanError || this.error) {
        Text(this.scanError || this.error).fontSize(14).fontColor($r('app.color.ui_attention'))
      }
      Button(this.manual?'粘贴完整链接':'分别输入地址和配对码').id('studio-form-mode')
        .height(44).width('100%').fontColor(accent).backgroundColor(fill).enabled(!this.busy && !this.scanning)
        .onClick(() => {
          this.manual=!this.manual
          this.address=''; this.code=''; this.scanError=''; this.onEdit()
        })
      if (this.updating) {
        Button(this.adding?'取消添加':'保留现有连接').height(44).width('100%').fontColor(accent)
          .backgroundColor(fill).enabled(!this.busy && !this.scanning).onClick(() => this.onCancel())
      }
    }.width('100%')
  }
}
