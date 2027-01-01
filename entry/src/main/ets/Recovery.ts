import type { Command, PhotoInfo, Thread } from './Wire'

export interface SnapshotVersion { eventLogId?: string; snapshotSequence?: number }

// HTTP returns full snapshots, so a sequence jump is a replacement, never a delta.
export function acceptSnapshot(previous: SnapshotVersion | undefined, next: SnapshotVersion): boolean {
  const versioned = typeof next.eventLogId === 'string' && !!next.eventLogId &&
    Number.isSafeInteger(next.snapshotSequence) && (next.snapshotSequence ?? -1) >= 0
  const legacy = next.eventLogId === undefined && next.snapshotSequence === undefined
  if (!previous?.eventLogId || !Number.isSafeInteger(previous.snapshotSequence)) return versioned || legacy
  if (!versioned) return false
  return next.eventLogId !== previous.eventLogId ||
    (next.snapshotSequence ?? -1) >= (previous.snapshotSequence ?? -1)
}
export interface StreamChange { kind: string; sequence?: number; event?: StreamTarget }
interface StreamTarget { threadId: string }
export function threadStreamChanged(item: StreamChange, threadId: string, cursor: number): boolean {
  if (item.kind === 'snapshot') return true
  return Number.isSafeInteger(item.sequence) && (item.sequence ?? -1) > cursor &&
    (item.kind !== 'event' || item.event?.threadId === threadId)
}

export interface OfflineEntry {
  command: Command
  workspaceKey: string
  environmentId: string
  projectId: string
  runtimeMode?: string
  interactionMode?: string
  attachment?: PhotoInfo
  attempted?: boolean
  error?: string
}

export function offlineMatches(entry: OfflineEntry, workspace: string, environment: string, thread: Thread): boolean {
  return entry.workspaceKey === workspace && entry.environmentId === environment &&
    entry.command.threadId === thread.id && entry.projectId === thread.projectId &&
    entry.runtimeMode === thread.runtimeMode && entry.interactionMode === thread.interactionMode &&
    !thread.deletedAt && !thread.archivedAt && !thread.pendingRuntimeRequest
}

export interface PendingSend {
  workspaceKey: string
  threadId: string
  commandId: string
  messageId: string
  appliesModel?: boolean
}

export function matchesSend(pending: PendingSend, workspaceKey: string, threadId: string,
  messageId: string, own: boolean): boolean {
  return own && pending.workspaceKey === workspaceKey && pending.threadId === threadId &&
    pending.messageId === messageId
}

export interface TextDelta { target?: string; id?: string; mirrorItemId?: string; offset?: number; chunk?: string; done?: boolean }
export function appendTextDelta(text: string, delta: TextDelta): string | undefined {
  if (!Number.isSafeInteger(delta.offset) || delta.offset === undefined || delta.offset < 0 ||
      typeof delta.chunk !== 'string' || delta.offset > text.length) return undefined
  const start = delta.offset
  const overlap = Math.min(text.length - start,delta.chunk.length)
  if (text.slice(start,start+overlap) !== delta.chunk.slice(0,overlap)) return undefined
  return text + delta.chunk.slice(overlap)
}
