// Run with the trusted local checkouts selected by audit.mjs. No Studio or device access.
import assert from 'node:assert/strict'
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { isDeepStrictEqual } from 'node:util'

const [, , android, candidate] = process.argv
const read = (...p) => readFileSync(join(...p), 'utf8')
const route = read(android, 'apps/mobile/src/features/usage/UsageRouteScreen.tsx')
const fmt = read(android, 'packages/shared/src/usageFormat.ts')
const ui = read(candidate, 'entry/src/main/ets/pages/Usage.ets')
function block(s, start, end) {
  const a=s.indexOf(start), b=s.indexOf(end,a+1)
  assert(a>=0 && b>a, 'Review extraction for '+start)
  return s.slice(a,b)
}
function compile(src, bindings) {
  const js=stripTypeScriptTypes('()=>{'+src.replace(/^export /gm,'' )+'}')
  return Function(...Object.keys(bindings),'return ('+js+')()')(...Object.values(bindings))
}
const make = compile(block(fmt,'const HOUR_MS','export function enumerateHourStarts')+
  block(fmt,'export function makeWindow','\n}\n')+'\n}\nreturn makeWindow', {UsageDay:{make:x=>x}})
const selected=block(route,'const selectWindow =','const refreshWindow =')
const select=compile('let result;const setWindowSelection=x=>{ result=x.window };\n'+selected+
  '\nreturn d=>{selectWindow(d);return result}',{makeWindow:(d,_,r)=>make(d,new Date(now),r)})
const refDefault=Number(route.match(/window: makeWindow\((\d+)\)/)[1])
const windows=[...block(route,'const WINDOW_OPTIONS','as const;').matchAll(/value: (\d+)/g)].map(x=>Number(x[1]))
const buttons=[...ui.matchAll(/this\.period\((\d+),/g)].map(x=>Number(x[1]))
assert(windows.length && buttons.length)
const click=block(ui,'period(days:', 'build()').match(/\.onClick\((\(\) => this\.read\([^)]*\))\)/)
assert(click,'Review window event handler')
let now, captured
const zone=()=>Intl.DateTimeFormat().resolvedOptions().timeZone
class Clock extends Date { constructor(...args){ super(...(args.length?args:[now])) } }
const page = compile(block(ui,'function localDay','@Component')+
  'class Page {registerBack(handler){this.backAction=handler} revision=0;readLimits(){} click(days){return ('+click[1]+')()}\n'+block(ui,'aboutToAppear()', 'aboutToDisappear()')+
  block(ui,'async read(days:', '@Builder')+'}\nreturn new Page()',{
    Date:Clock, i18n:{getTimeZone:()=>({getID:zone})},
    studioRead:async (_,method,q)=>{captured={method,q};return {...q,sources:[]}},usageRows:()=>[]
  })
function query(value) {
  return Object.fromEntries(['sinceDay','untilDay','sinceTime','untilTime','resolution','timeZone'].map(k=>[k,value[k]]))
}
let failed=0, total=0
for (const tz of ['Asia/Shanghai','America/Los_Angeles']) {
  process.env.TZ=tz
  for (const instant of ['2026-03-09T00:30:00','2026-11-01T23:43:58.910']) {
    now=instant
    for (const d of [null,...windows]) {
      captured=undefined
      const expected=query(d===null?make(refDefault,new Date(now)):select(d))
      const present=d===null||buttons.includes(d)
      if (d===null) await page.aboutToAppear()
      else if (present) await page.click(d)
      if (present) assert.equal(captured?.method,'server.getUsageSummary','No request captured')
      const actual=present?query(captured.q):null
      const ok=isDeepStrictEqual(actual,expected)
      if(!ok) failed++
      console.log(JSON.stringify({case:d??'initial',tz,expected,actual,ok}))
      total++
    }
  }
}
console.log('Usage windows:',failed,'differences in',total,'cases')
if(failed){console.log('PARITY_DIFFERENCE');process.exitCode=1}
