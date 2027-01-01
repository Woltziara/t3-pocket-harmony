import { common, wantAgent } from '@kit.AbilityKit'
import { notificationManager } from '@kit.NotificationKit'

export const reminderKey = 'pocketReminder'
const reminderId = 1701

export async function notificationAllowed():Promise<boolean> {
  return await notificationManager.isNotificationEnabled()
}

export async function openReminderSettings(context:common.UIAbilityContext):Promise<void> {
  await notificationManager.openNotificationSettings(context)
}

export async function askNotifications(context: common.UIAbilityContext): Promise<boolean> {
  if (!await notificationManager.isNotificationEnabled()) await notificationManager.requestEnableNotification(context)
  return await notificationManager.isNotificationEnabled()
}

export async function notifyLocally(context: common.UIAbilityContext, route: string,
  isRequest: boolean, stillRelevant: () => boolean): Promise<void> {
  if (!await notificationManager.isNotificationEnabled() || !stillRelevant()) return
  const target = await wantAgent.getWantAgent({
    wants:[{bundleName:context.abilityInfo.bundleName, abilityName:'EntryAbility',
      parameters:{pocketReminder:route}}],
    operationType:wantAgent.OperationType.START_ABILITY, requestCode:reminderId,
    wantAgentFlags:[wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
  })
  if (!stillRelevant()) return
  await notificationManager.publish({
    id:reminderId, wantAgent:target, autoDeletedTime:Date.now()+30*60*1000,
    content:{
      notificationContentType:notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal:{title:'T3 Pocket',text:isRequest ? 'Studio 有一项工作需要你处理' : 'Studio 有新的运行结果'}
    }
  })
}

export async function cancelReminder(): Promise<void> {
  try { await notificationManager.cancel(reminderId) } catch (e) {}
}
