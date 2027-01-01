import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { settingsEntries, settingsResults, settingsTitle, threadCacheKeys } from '../entry/src/main/ets/SettingsIndex.ts'

const panel = readFileSync(new URL('../entry/src/main/ets/pages/SettingsPanel.ets', import.meta.url),'utf8')
const callbacks = panel.slice(panel.indexOf('  back(): void'), panel.indexOf('  @Builder\n  option('))
const Settings = Function('threadCacheKeys', stripTypeScriptTypes('class Settings {\n' + callbacks + '\n}\nSettings') + '\nreturn Settings')(threadCacheKeys)

test('search reaches nested pages, respects parent, and handles empty input', () => {
  const paths = settingsEntries.map(item => item.path)
  assert.equal(new Set(paths).size, paths.length)
  assert.deepEqual(settingsResults('', '   ').map(entry => entry.path), paths.filter(p => !p.includes('/')))
  for (const entry of settingsEntries) {
    const parent = entry.path.split('/').slice(0,-1).join('/')
    assert.ok(settingsResults(parent, '').includes(entry))
    assert.equal(settingsTitle(entry.path), entry.title)
    assert.ok(settingsResults('', entry.title).includes(entry))
  }
  assert.deepEqual(settingsResults('', '  mCp ').map(x => x.path), ['tools'])
  assert.deepEqual(settingsResults('', '缓存').map(x => x.path), ['about/storage'])
  assert.deepEqual(settingsResults('about/licenses', 'MIT').map(x => x.path), ['about/licenses/t3'])
  assert.deepEqual(settingsResults('', 'no-such-section'), [])
})

test('back walks the visible hierarchy and exits only from the root', () => {
  const page = new Settings()
  page.page = 'about/licenses/t3'
  let exited = 0
  page.close = () => { exited++ }
  for (const target of ['about/licenses', 'about', '']) {
    page.back()
    assert.equal(page.page, target)
    assert.equal(exited, 0)
  }
  page.back()
  assert.equal(exited, 1)
})

test('cache clear requires confirmation and preserves drafts, queued commands, pairing and preferences', async () => {
  const page = new Settings()
  const prefs = new Map(['cached:draft:A:one', 'cached:draft:B:two', 'draft:A:one', 'outbox:draft:A:one',
    'model:draft:A:one', 'cached:', 'device', 'studioKeys', 'appearance', 'draft:cached:one'].map(k => [k,true]))
  const expected = [...prefs.keys()].slice(2)
  let dialog
  page.getUIContext = () => ({ showAlertDialog: value => { dialog = value } })
  let flushed = 0
  page.prefs = {
    getAllSync: () => Object.fromEntries(prefs),
    deleteSync: key => prefs.delete(key),
    flush: async () => { flushed++ }
  }
  page.inspectCache()
  assert.equal(page.cacheCount, 2)
  page.confirmClear()
  dialog.primaryButton.action()
  assert.equal(prefs.size, expected.length + 2)
  page.confirmClear()
  prefs.set('cached:draft:C:new',true)
  dialog.secondaryButton.action()
  await Promise.resolve()
  assert.equal(flushed,1)
  assert.deepEqual([...prefs.keys()], [...expected, 'cached:draft:C:new'])
  assert.equal(page.cacheCount, 1)
  page.prefs.flush = async () => { throw new Error('storage unavailable') }
  await page.clearCache([...prefs.keys()])
  assert.match(page.cacheStatus, /重试/)
  assert.equal(page.clearing, false)
  assert.deepEqual([...prefs.keys()],expected)
  page.prefs = undefined
  page.inspectCache()
  assert.match(page.cacheStatus, /无法读取/)
})

test('on-device T3 Code notice matches the distributed MIT notice', () => {
  const text = readFileSync(new URL('../licenses/T3-Code-MIT.txt', import.meta.url),'utf8')
  assert.equal(panel.split('const t3Notice = `')[1].split('`')[0],text.trim())
})

test('review maps the assigned Android settings routes once each', () => {
  const table = path => readFileSync(new URL(path,import.meta.url),'utf8').trimEnd().split('\n').map(row => row.split('\t'))
  const routes = table('./parity/routes.tsv').slice(1)
  const expected = routes.filter(([name],index) => (index < 63 && name !== 'SettingsUsageSource') || name === 'SettingsLegal')
  const reviewed = table('./parity/settings-review.tsv')
  assert.deepEqual(reviewed.map(row => row[0]),expected.map(row => row[0]))
  for (const row of reviewed) {
    assert.equal(row.length,6)
    assert.ok(row.every(item => item.trim().length))
    assert.match(row[1],/^apps\/mobile\/src\/.*\.tsx:[1-9]\d*$/)
    assert.ok(['源码对应','已修待设备','确认差异','条件受限'].includes(row[4]))
  }
})

import { navigationOrder, navigationSlots, hiddenTabs, moveTab, toggleTab } from '../entry/src/main/ets/SettingsIndex.ts'

test('navigation restores order, shared project slot and hidden tabs across serialized edits', () => {
  const standard = ['threads','pullRequests','issues','usage']
  assert.deepEqual(navigationOrder(''),standard)
  assert.deepEqual(navigationOrder('usage,wrong,usage,threads|threads'),['usage','threads','pullRequests','issues'])
  assert.deepEqual(hiddenTabs('|usage,usage,threads,unknown'),['usage'])
  let config = moveTab('', 'usage', -100)
  assert.deepEqual(navigationSlots(config,'pr',true,true),['usage','threads','pullRequests'])
  config = toggleTab(config,'pullRequests')
  assert.deepEqual(navigationSlots(config,'pr',true,true),['usage','threads','issues'])
  assert.deepEqual(navigationSlots(config,'pr',true,false),['usage','threads'])
  config = toggleTab(config,'issues')
  config = toggleTab(config,'usage')
  assert.deepEqual(navigationSlots(config,'issues',true,true),['threads'])
  assert.equal(toggleTab(config,'threads'),config)
  assert.equal(moveTab(config,'settings',1),config)
  config = toggleTab(config,'issues')
  assert.deepEqual(navigationSlots(config,'pr',false,true),['threads','issues'])
  config = toggleTab(config,'pullRequests')
  assert.deepEqual(navigationSlots(config,'issues',true,true),['threads','issues'])
  assert.deepEqual(navigationSlots(config,'issues',true,false),['threads','pullRequests'])
  assert.deepEqual(navigationSlots('','issues',true,true),['threads','issues','usage'])
  assert.match(panel, /this.navigationConfig = ''; this.save\(\)/)
})

test('navigation cannot drop chat, show an explicitly hidden slot or duplicate the shared project slot', () => {
  for (let mask = 0; mask < 8; mask++) {
    let config = ''
    const entries = ['pullRequests','issues','usage']
    entries.forEach((tab,index) => {
      if (mask & (1 << index)) config = toggleTab(config,tab)
    })
    for (const tab of navigationOrder(config)) {
      for (const direction of [-1,1]) {
        const next = moveTab(config,tab,direction)
        for (const last of ['issues','pr']) {
          for (const pulls of [false,true]) {
            for (const issues of [false,true]) {
              const slots = navigationSlots(next,last,pulls,issues)
              assert.equal(slots.filter(item => item === 'threads').length,1)
              assert.equal(slots.includes('usage'),(mask & 4) === 0)
              assert.ok(!slots.some(item => hiddenTabs(config).includes(item)))
              assert.ok(!slots.includes('pullRequests') || !slots.includes('issues'))
              assert.deepEqual(slots, navigationOrder(next).filter(item => slots.includes(item)))
            }
          }
        }
      }
    }
  }
})

test('client storage scopes to the active pairing, counts UTF-8, and refuses ambiguous lookalike keys', async () => {
  const page = new Settings()
  page.session = {workspaceKey:'Studio:A'}
  const cacheA = 'cached:draft:Studio%3AA:one'
  const cacheB = 'cached:draft:Studio%3AA2:one'
  const cacheC = 'cached:draft:Studio%3AB:one'
  const prefs = new Map([[cacheA,'设备⚡'],[cacheB,'hidden workspace'],[cacheC,'other'],
    ['draft:Studio%3AA:one','keep'],['queue-edit:draft:Studio%3AA:one','keep']])
  page.prefs = {getAllSync:() => Object.fromEntries(prefs), deleteSync:k => prefs.delete(k), flush:async () => {}}
  let dialog
  page.getUIContext = () => ({showAlertDialog: value => { dialog=value }})
  page.inspectCache()
  assert.equal(page.workspaceCount,1)
  assert.equal(page.workspaceBytes,Buffer.byteLength('设备⚡'))
  assert.equal(page.cacheCount,3)
  assert.equal(page.cacheBytes,Buffer.byteLength('设备⚡hidden workspaceother'))
  page.confirmClear(true)
  assert.match(dialog.title,/当前环境/)
  dialog.secondaryButton.action()
  await Promise.resolve()
  assert.equal(page.workspaceCount,0)
  assert.equal(page.cacheCount,2)
  assert.ok(!prefs.has(cacheA))
  assert.deepEqual([...prefs.keys()],[cacheB,cacheC,'draft:Studio%3AA:one','queue-edit:draft:Studio%3AA:one'])
  page.session = {workspaceKey:''}
  assert.deepEqual(page.activeCache([...prefs.keys()]),[])
})

import { navigationEditable, preferenceTabs, projectScopes, activeProjectScope, groupingMode, scopeName } from '../entry/src/main/ets/SettingsIndex.ts'

test('only optional navigation entries appear with the current four registered tabs',()=>{
  assert.equal(navigationEditable(),false)
  assert.equal(navigationEditable(5),true)
  assert.deepEqual(preferenceTabs(''),['pullRequests','issues','usage'])
  assert.deepEqual(preferenceTabs('usage,threads,issues,pullRequests|usage'),['usage','issues','pullRequests'])
  assert.match(panel,/if \(navigationEditable\(\)\) \{\s*Button\('↑'\)/)
})

test('project filters use origin identity, group the same subfolder and retain physical ids',()=>{
  const project=(id,root,folder='',canonicalKey='forge/qa')=>({id,title:'Studio '+id,workspaceRoot:root+folder,
    repositoryIdentity:{canonicalKey,rootPath:root}})
  const items=[project('src','/repo','/src'),project('docs','/repo','/docs'),
    project('base','/repo'),project('mirror','/mirror','/src','fork/qa'),
    project('other','/other','','forge/other'),{...project('closed','/repo'),archivedAt:'2026-03-01'}]
  items[3].repositoryIdentity.origin={canonicalKey:'forge/qa'}
  const before=structuredClone(items)
  const merged=projectScopes(items,'repository')
  assert.deepEqual(merged.map(x=>x.members),[['src','docs','base','mirror'],['other']])
  assert.equal(merged[0].id,'base')
  assert.match(scopeName(merged[0]),/Studio base/)
  assert.deepEqual(activeProjectScope(items,'repository','mirror').members,merged[0].members)
  assert.deepEqual(projectScopes(items,'repository_path').map(x=>x.members),
    [['src','mirror'],['docs'],['base'],['other']])
  assert.equal(projectScopes(items,'separate').length,5)
  assert.equal(groupingMode('old-version'),'repository')
  assert.equal(activeProjectScope(items,'separate','closed'),undefined)
  assert.equal(activeProjectScope(items,'repository',''),undefined)
  assert.deepEqual(items,before)
})

test('matching display names never imply the same repository; Windows paths fold case and POSIX does not',()=>{
  const identity={canonicalKey:'sample',rootPath:'D:\\Work'}
  const pairs=[{id:'a',title:'One',workspaceRoot:'d:/work/Client/',repositoryIdentity:identity},
    {id:'b',title:'Two',workspaceRoot:'D:\\WORK\\client',repositoryIdentity:identity},
    {id:'c',title:'One',workspaceRoot:'/root/Client',repositoryIdentity:{...identity,rootPath:'/root'}},
    {id:'d',title:'One',workspaceRoot:'/root/client',repositoryIdentity:{...identity,rootPath:'/root'}},
    {id:'e',title:'One',workspaceRoot:'/other/client'},{id:'f',title:'One'},
    {id:'g',title:'One',repositoryIdentity:{canonicalKey:'reserved\0name'}},
    {id:'h',title:'One',repositoryIdentity:{canonicalKey:'reserved\0name'}}]
  assert.deepEqual(projectScopes(pairs,'repository_path').map(x=>x.members),
    [['a','b','d'],['c'],['e'],['f'],['g'],['h']])
  assert.deepEqual(projectScopes(pairs,'separate').map(x=>x.members),
    [['a','b'],['c'],['d'],['e'],['f'],['g'],['h']])
})
