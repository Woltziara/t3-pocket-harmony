import { UIAbility } from '@kit.AbilityKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { window } from '@kit.ArkUI'

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      stage.loadContent('pages/Index').catch(() => hilog.error(0, 'T3Pocket', 'Cannot load main page'))
    } catch (e) { hilog.error(0, 'T3Pocket', 'Window not ready') }
  }
}
