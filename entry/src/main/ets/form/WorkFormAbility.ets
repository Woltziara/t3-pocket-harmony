import { Want } from '@kit.AbilityKit'
import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit'
import { binding, rememberForm, savedSummary } from './WorkSummary'

export default class WorkFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = want.parameters?.[formInfo.FormParam.IDENTITY_KEY]
    if (typeof id === 'string') rememberForm(this.context,id,true).catch(() => {})
    return binding(savedSummary(this.context))
  }
  onUpdateForm(formId: string): void {
    formProvider.updateForm(formId,binding(savedSummary(this.context))).catch(() => {})
  }
  onRemoveForm(formId: string): void {
    rememberForm(this.context,formId,false).catch(() => {})
  }
}
