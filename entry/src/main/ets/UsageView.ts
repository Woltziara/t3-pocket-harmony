import type { UsageBucket, UsageSummary, UsageRow } from './Wire'

export interface PeriodTotal {
  key:string
  cost:number
  tokens:number
  partial:boolean
}

export function periodTotals(buckets:UsageBucket[]): PeriodTotal[] {
  const totals = new Map<string,PeriodTotal>()
  for (const bucket of buckets) {
    const key = bucket.hourStart || bucket.day
    const t = bucket.totals
    const tokens = t.uncachedInputTokens + t.cachedInputTokens + t.cacheCreationTokens + t.outputTokens
    const row:PeriodTotal = totals.get(key) || {key:key,cost:0,tokens:0,partial:false}
    row.tokens += tokens
    row.cost += bucket.costUsd
    row.partial = row.partial || bucket.unpricedRecords > 0
    totals.set(key,row)
  }
  return Array.from(totals.values()).sort((a:PeriodTotal,b:PeriodTotal) => a.key.localeCompare(b.key))
}

export function filteredUsage(summary:UsageSummary, provider:string, model:string):UsageSummary {
  const buckets = summary.buckets.filter((v:UsageBucket) =>
    (!provider || v.provider === provider) && (!model || v.model === model))
  return {contractVersion:summary.contractVersion,sinceDay:summary.sinceDay,untilDay:summary.untilDay,
    timeZone:summary.timeZone,buckets:buckets,sources:summary.sources}
}

export function rankedUsage(rows:UsageRow[], metric:string):UsageRow[] {
  return rows.slice().sort((a:UsageRow,b:UsageRow) => metric === 'cost' ? b.cost - a.cost : b.tokens - a.tokens)
}

export interface AnnualPrompt { t:number; at:number; f:string; m?:number; phone?:number; untyped?:number }
interface AnnualModel { name:string; family:string }
export interface AnnualHistory { threads:string[]; prompts:AnnualPrompt[]; models:AnnualModel[] }
export interface AnnualStats {
  messages:number; days:number; sessions:number; mobile:number; longest:number; peakHour:number; model:string
}

export function annualStats(history: AnnualHistory): AnnualStats {
  const days = new Set<number>()
  const threads = new Set<number>()
  const hours = new Array<number>(24).fill(0)
  const models = new Map<string,number>()
  let mobile = 0
  let messages = 0
  for (const item of history.prompts) {
    if (item.untyped || !Number.isFinite(item.at) || !history.threads[item.t]) continue
    const date = new Date(item.at)
    if (!Number.isFinite(date.getTime())) continue
    days.add(Date.UTC(date.getFullYear(),date.getMonth(),date.getDate())/86400000)
    threads.add(item.t)
    hours[date.getHours()]++
    if (item.phone) mobile++
    messages++
    const title = item.m === undefined ? item.f : history.models[item.m]?.name || item.f
    models.set(title,(models.get(title) || 0)+1)
  }
  let run = 0
  let longest = 0
  let previous = -2
  for (const day of Array.from(days).sort((a:number,b:number) => a-b)) {
    run = day === previous+1 ? run+1 : 1
    longest = Math.max(run,longest)
    previous = day
  }
  let favorite = ''
  let count = 0
  models.forEach((n:number,label:string) => {
    if (n > count) { count = n; favorite = label }
  })
  return {messages:messages,days:days.size,sessions:threads.size,mobile:mobile,longest:longest,
    peakHour:hours.indexOf(Math.max(...hours)),model:favorite}
}

export function limitPace(reset: string, minutes: number,remaining: number,now:number):string {
  const end=Date.parse(reset)
  if (!Number.isFinite(end) || !Number.isFinite(minutes) || minutes<=0 || !Number.isFinite(remaining)) return ''
  const elapsed=Math.max(0,Math.min(1,(minutes*60000-(end-now))/(minutes*60000)))
  const gap=100-remaining-elapsed*100
  return gap>5 ? '快于进度' : gap< -5 ? '慢于进度' : '符合进度'
}
