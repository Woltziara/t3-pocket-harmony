// Android T3FoldPostureModule.kt and alignListPaneToHinge. All lengths here are vp.
export interface Crease {
  x: number
  y: number
  width: number
  height: number
}
export interface PaneSplit {
  list: number
  gap: number
}

export function bentAxis(previous: boolean, angle: number | undefined, halfOpen: boolean): boolean {
  if (angle === undefined || !Number.isFinite(angle) || angle < 0 || angle > 180) return halfOpen
  return previous ? angle < 175 : angle <= 170
}

export function foldedAxes(status: number): boolean[] {
  // Harmony dual-axis values encode the second axis in the tens position.
  return [status === 3 || status === 13 || status === 23, status >= 21 && status <= 23]
}

// The window may already avoid system bars. Apply only the overlap with the root.
export function remainingInset(inset: number, consumed: number): number {
  return Math.max(0,inset - Math.max(0,consumed))
}

export function alignedSplit(width: number, height: number, leading: number, creases: Crease[]): PaneSplit {
  const none: PaneSplit = {list:0,gap:0}
  if (width < 600 || height < 600) return none
  for (const crease of creases) {
    if (crease.width < 0 || crease.height <= crease.width ||
      Math.min(height,crease.y + crease.height) - Math.max(0,crease.y) < height / 2) continue
    // Android chooses the first vertical folding feature, even if it cannot fit both panes.
    const list = crease.x - leading
    if (list < 280 || width - crease.x - crease.width < 320) return none
    return {list:list,gap:crease.width}
  }
  return none
}

export function creaseAxis(index: number,count: number,rotation: number): number {
  return count === 2 && rotation === 0 ? 1-index : index
}
