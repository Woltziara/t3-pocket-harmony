// Trusted snapshots only. Compare actual pure functions and isolated Index handlers, no network.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { stripTypeScriptTypes } from 'node:module'
import { isDeepStrictEqual } from 'node:util'

const [, , android, harmony] = process.argv
const mobile = path => readFileSync(join(android, 'apps/mobile/src', path), 'utf8')
const runtime = path => readFileSync(join(android, 'packages/client-runtime/src', path), 'utf8')
const app = path => readFileSync(join(harmony, 'entry/src/main/ets', path), 'utf8')
function compile(source, exports, visible) {
  const js = stripTypeScriptTypes(source.replace(/^export /gm, ''))
  return Function('visible','"use strict";\n' + js + '\nreturn {' + exports + '}')(visible)
}
function between(source, from, until) {
  const start = source.indexOf(from)
  const end = source.indexOf(until, start + 1)
  if (start < 0 || end <= start) throw Error('review extraction: ' + from)
  return source.slice(start, end)
}

let differences = 0
let unknown = 0
let checks = 0
function check(name, expected, actual) {
  checks++
  if (!isDeepStrictEqual(expected, actual)) {
    differences++
    console.log(JSON.stringify({ name, expected, actual }))
  }
}
function probe(name, test) {
  try { test() } catch (error) {
    unknown++
    console.error('UNVERIFIED', name, error.message)
  }
}

probe('sources', () => {
  const page = app('pages/Index.ets')
  const wire = compile(app('Wire.ts'), 'visible,threadShelves,nextGroupToggles,workspaceLayout,androidSidebarWidth')
  const sidebar = mobile('features/threads/ThreadNavigationSidebar.tsx')
  probe('sidebar', () => {
    const layout = mobile('lib/layout.ts')
    const { deriveLayout } = compile(between(layout,'function clamp','export function deriveThreadArrangementSizing') +
      between(layout,'export function deriveLayout','export interface VerticalHinge'), 'deriveLayout')
    check('sidebar binding', true, page.includes('workspaceLayout(width,height)') && page.includes('androidSidebarWidth(this.viewportWidth)'))
    // Android default without a hinge, custom resize or insets.
    for (const height of [599,600,900]) {
      for (const width of [599,600,719,720,875,1000,1189,1440]) {
        const ref = deriveLayout({width,height})
        const actual = wire.workspaceLayout(width,height)
        check('layout '+width+'x'+height, {compact:'phone',medium:'drawer',expanded:'split'}[ref.variant], actual)
        if (ref.listPaneWidth !== null) check('width '+width,ref.listPaneWidth,wire.androidSidebarWidth(width))
      }
    }
  })

  probe('grouping', () => {
    const groups = runtime('state/threadGroups.ts')
    const ref = compile(between(groups,'export function placePinnedGroups','type Pinnable') +
      between(groups,'const threadGroupStartsCollapsed','type Listed'), 'placePinnedGroups,threadGroupCollapsed,toggleThreadGroupCollapse')
    const group = {id:'g',name:'group'}
    const pinned = [{id:'p',group,pinnedAt:'2026-01-01'}]
    const active = [{id:'a',group},{id:'b'}]
    const rows = [...pinned,...active,{id:'s',group,settledOverride:'settled'},{id:'z',group,snoozedUntil:'2030-01-01'}]
    ref.placePinnedGroups(pinned,active)
    const ids = rows => rows.map(row=>row.id).sort()
    let expected = [], actual = []
    for (const section of ['pinned','settled','active','snoozed','snoozed']) {
      const blocks = wire.threadShelves(rows,actual,Date.UTC(2026,1))
      check('pin promotes active group only',ids(pinned),ids(blocks.filter(b=>b.section==='pinned').flatMap(b=>b.items)))
      check('no lost or duplicate rows',ids(rows),ids(blocks.flatMap(b=>b.items)))
      for (const block of blocks.filter(b=>b.name)) {
        check('collapse '+block.section,ref.threadGroupCollapsed(block.section,'g',new Set(expected)),block.collapsed)
      }
      expected = ref.toggleThreadGroupCollapse(expected,section,'g')
      actual = wire.nextGroupToggles(actual,section==='pinned'||section==='active' ? 'g' : section+':g')
      check('toggle '+section,expected,actual)
    }
  })

  probe('local search', () => {
    const palette = readFileSync(join(android,'packages/shared/src/paletteSearch.ts'),'utf8')
    // These probes never cut snippets. Keep the unused grapheme dependency unbound.
    const ref = compile('const WORKTREE_BRANCH_PREFIX="t3";\n'+palette.replace(/^import .*$/gm,''),'foldSearchQuery,scoreThreadSearch')
    const row = {title:'Café report',id:'abc-123456789',branch:'feature/lighthouse',projectId:'p',updatedAt:'2026-01-01'}
    const shell = {projects:[{id:'p',title:'Pangolin'}],threads:[row]}
    const subject = {...row,projectTitle:'Pangolin',activityAt:null}
    for (const q of ['report','cafe','Pangolin',row.id,'lighthouse','absent']) {
      const expected = ref.scoreThreadSearch(ref.foldSearchQuery(q),subject,Date.UTC(2026,1),{picks:false}) !== null
      check('query '+q,expected,wire.visible(shell,'',q).length===1)
    }
    if (!sidebar.includes('contentOnlyThreadKeys.has(key)') || !sidebar.includes('requestThreadMessageJump(')) throw Error('review row selection')
    const handler = between(page,'chooseRow(t: Thread)','toggleRow(id: string)')
    const {Page} = compile('class Page {rememberSearch(){} open(id){this.opened=id} '+handler+'}','Page',wire.visible)
    for (const search of ['report','absent']) {
      const instance = Object.assign(new Page(), shell, {selectedIds:[],search,
        historyHits:[{threadId:row.id,messageId:'hit'}]})
      instance.chooseRow(row)
      check('open '+search,row.id,instance.opened)
      check('jump '+search,search==='report' ? '' : 'hit',instance.searchDestination)
    }
  })

  probe('recent searches', () => {
    const ref = compile(runtime('searchQueryHistory.ts'),'rememberSearchQuery')
    if (!sidebar.includes('rememberSearch(searchQuery)') || !sidebar.includes('active={searchActive && !searching}')) throw Error('review Android sidebar')
    const choose = between(page,'chooseRow(t: Thread)','toggleRow(id: string)')
    check('row remembers query',true,/this\.rememberSearch\(this\.search\)/.test(choose))
    check('recent overlay',true,/this\.historyRows\(\)/.test(page))
    check('clear action',true,/this\.clearSearches\(\)/.test(page))
    check('reuse',true,/this\.search\s*=\s*term\b/.test(between(page,'historyRows()','chooseRow(t: Thread)')))
    check('read history',true,page.includes("getSync('threadSearchHistory'"))
    check('store history',true,page.includes("putSync('threadSearchHistory', this.recentSearches)"))
    check('delete history',true,page.includes("deleteSync('threadSearchHistory')"))
    if (!page.includes('rememberSearch(')) return
    const method = name => between(page,'\n  '+name+'(','\n  }')+'\n  }'
    const {Page} = compile('class Page { recentSearches=[]; saveSettings(){this.saved=this.recentSearches.slice()}'+method('rememberSearch')+method('clearSearches')+'}','Page')
    const instance = new Page()
    let queries = []
    for (const value of ['   ', ...Array.from({length:12},(_,i)=>'Q'+i),' Q5 ','q5','']) {
      queries = ref.rememberSearchQuery(queries,value)
      instance.rememberSearch(value)
      check('history '+value,queries,instance.recentSearches)
    }
    check('saved',queries,instance.saved)
    instance.clearSearches()
    check('clear',[],instance.recentSearches)
    check('clear saved',[],instance.saved)
  })
})
console.log({checks,differences,unknown})
process.exitCode = unknown || !checks ? 2 : differences ? 1 : 0
