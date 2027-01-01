import { inputMethod } from '@kit.IMEKit'

@Component
export struct SearchField {
  @Link query: string
  @Prop hint: string
  @Prop fieldId: string
  onSubmit: () => void = () => {}
  @Prop focusOnMount: boolean = false
  @State editing: boolean = false

  aboutToAppear(): void {
    if (this.focusOnMount) this.open()
  }
  private timer: number = -1
  private input: TextInputController = new TextInputController()

  aboutToDisappear(): void { clearTimeout(this.timer) }

  open(): void {
    this.editing = true
    this.timer = setTimeout(() => {
      if (!this.editing) return
      this.getUIContext().getFocusController().requestFocus(this.fieldId)
      this.input.caretPosition(this.query.length)
    },80)
  }

  build() {
    Row({space:6}) {
      if (this.editing) {
        TextInput({placeholder:this.hint,text:this.query,controller:this.input})
          .id(this.fieldId).type(InputType.Normal).enableAutoFill(false).enableKeyboardOnFocus(false)
          .height(44).layoutWeight(1).fontSize(15).padding(0).backgroundColor(Color.Transparent)
          .fontColor($r('app.color.ui_text')).placeholderColor($r('app.color.ui_muted'))
          .onChange((text: string) => { this.query = text })
          .onSubmit(() => this.onSubmit())
          .onFocus(() => {
            clearTimeout(this.timer)
            this.timer = setTimeout(() => {
              if (this.editing) inputMethod.getController().showTextInput().catch(() => {})
            },160)
          })
          .onBlur(() => { clearTimeout(this.timer); this.editing = false })
      } else {
        Row({space:10}) {
          Shape() {
            Path({commands:'M 15 9 A 6 6 0 1 1 3 9 A 6 6 0 1 1 15 9 M 13.5 13.5 L 20 20'})
              .stroke($r('app.color.ui_muted')).strokeWidth(1.8).strokeLineCap(LineCapStyle.Round).fill(Color.Transparent)
          }.viewPort({x:0,y:0,width:this.getUIContext().px2vp(23),height:this.getUIContext().px2vp(23)})
            .width(20).height(20)
          Text(this.query || this.hint).fontSize(15).fontColor(this.query ? $r('app.color.ui_text') : $r('app.color.ui_muted'))
            .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
        }.layoutWeight(1).height(44).accessibilityText(this.hint).onClick(() => this.open())
      }
      if (this.query) {
        Button('×').fontSize(20).width(40).height(44).padding(0).backgroundColor(Color.Transparent)
          .fontColor($r('app.color.ui_muted')).accessibilityText('清空搜索')
          .onClick(() => { this.query = '' })
      }
    }.height(44).width('100%').padding({left:12,right:4}).borderRadius(16).backgroundColor($r('app.color.ui_fill'))
  }
}
