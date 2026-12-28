import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { formBindingData, formProvider } from '@kit.FormKit'

export interface WorkSummary { active: number; needsYou: number; timestamp: number; refreshLabel: string }
const storeName = 'work-summary'
const formIdsKey = 'installedForms'
const summaryKey = 'summary'
const empty: WorkSummary = {active:0,needsYou:0,timestamp:0,refreshLabel:'在应用中同步'}

function storage(context: common.Context): preferences.Preferences {
  return preferences.getPreferencesSync(context,{name:storeName})
}

function registered(store: preferences.Preferences): string[] {
  const ids = JSON.parse(String(store.getSync(formIdsKey,'[]'))) as string[]
  return Array.isArray(ids) ? ids : []
}

export function binding(summary: WorkSummary): formBindingData.FormBindingData {
  return formBindingData.createFormBindingData(summary)
}

export function savedSummary(context: common.Context): WorkSummary {
  try { return JSON.parse(String(storage(context).getSync(summaryKey,JSON.stringify(empty)))) as WorkSummary }
  catch (e) { return empty }
}

export async function rememberForm(context: common.Context,formId: string,added: boolean): Promise<void> {
  if (!/^\d{1,30}$/.test(formId)) return
  const store = storage(context)
  const forms = new Set(registered(store))
  if (added) forms.add(formId)
  else forms.delete(formId)
  store.putSync(formIdsKey,JSON.stringify(Array.from(forms)))
  await store.flush()
}

export async function updateWorkSummary(context: common.Context,summary: WorkSummary): Promise<void> {
  const store = storage(context)
  const prior = savedSummary(context)
  // The card counts never contain thread, project, account or environment identifiers.
  if (summary.timestamp > 0 && prior.timestamp > 0 &&
      summary.timestamp - prior.timestamp < 45*60*1000) return
  store.putSync(summaryKey,JSON.stringify(summary))
  await store.flush()
  const forms = registered(store)
  await Promise.all(forms.map((id: string) => formProvider.updateForm(id,binding(summary)).catch(() => {})))
}
