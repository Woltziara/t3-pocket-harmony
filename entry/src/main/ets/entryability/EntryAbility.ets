import { UIAbility, Want } from '@kit.AbilityKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { window } from '@kit.ArkUI'
import { reminderKey } from '../Reminder'

export default class EntryAbility extends UIAbility {
  onCreate(want: Want): void { this.handleReminder(want) }
  onNewWant(want: Want): void { this.handleReminder(want) }
  onForeground(): void { AppStorage.setOrCreate('pocketForeground',true) }
  onBackground(): void { AppStorage.setOrCreate('pocketForeground',false) }
  private handleReminder(want: Want): void {
    const route = want.parameters?.pocketReminder
    if (typeof route === 'string' && route.length <= 1024) AppStorage.setOrCreate(reminderKey,route)
  }
  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      stage.loadContent('pages/Index').catch(() => hilog.error(0, 'T3Pocket', 'Cannot load main page'))
    } catch (e) { hilog.error(0, 'T3Pocket', 'Window not ready') }
  }
}
