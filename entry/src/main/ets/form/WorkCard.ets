const storage = new LocalStorage()

interface OpenPocketCard { action: string; abilityName: string }

@Entry(storage)
@Component
struct WorkCard {
  @LocalStorageProp('active') active: number = 0
  @LocalStorageProp('needsYou') needsYou: number = 0
  @LocalStorageProp('timestamp') timestamp: number = 0
  @LocalStorageProp('refreshLabel') refreshLabel: string = '在应用中同步'

  openPocket(): void {
    const action: OpenPocketCard = {action:'router',abilityName:'EntryAbility'}
    postCardAction(this,action)
  }

  build() {
    Column({space:7}) {
      Text('T3 Pocket').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#15252C')
      if (this.timestamp > 0) {
        Text(this.needsYou + ' 项待办 · ' + this.active + ' 项进行中')
          .fontSize(13).fontColor('#15252C').maxLines(2)
        Text('上次同步 ' + this.refreshLabel).fontSize(11).fontColor('#415760').maxLines(2)
      } else {
        Text('打开应用同步').fontSize(13).fontColor('#415760')
      }
    }.width('100%').height('100%').padding(13).alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center).backgroundColor('#E4F0EE')
      .onClick(() => this.openPocket())
  }
}
