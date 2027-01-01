import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import assert from 'node:assert/strict'
import {stripTypeScriptTypes} from 'node:module'
const [android,root='.']=process.argv.slice(2)
const page=file=>readFileSync(join(root,'entry/src/main/ets/pages',file),'utf8')
const native=file=>readFileSync(join(android,'apps/mobile-nitro/src/features',file),'utf8')
let count=0,failed=0
function number(text,pattern){
  const all=[...text.matchAll(pattern)]
  if(all.length!==1)throw Error('ambiguous or missing '+pattern)
  return Number(all[0][1])
}
function compare(label,expected,actual){
  count++
  if(actual!==expected){failed++;console.log('DIFF',label,expected,actual)}
}
try{
  const data=page('ReviewData.ts')
  const query=data.match(/^export function listRequest\([\s\S]*?^}/m)?.[0]
  assert(query)
  const listRequest=Function(stripTypeScriptTypes(query.replace('export ',''))+';return listRequest')()
  const pr=number(native('pull-requests/pullRequestList.ts'),/const PR_LIST_PAGE_SIZE = (\d+);/g)
  const issue=number(native('issues/IssuesScreen.tsx'),/\blimit: (\d+),/g)
  for(const state of ['open','closed','all']){
    for(const project of ['','qa']){
      for(const isPr of [true,false]){
        const payload=listRequest(isPr,project,state,'',[],'')
        compare(isPr?'PR':'Issue',isPr?pr:issue,payload.limit)
      }
    }
  }
  for(const [screen,candidate,model] of [
    ['thread/git/GitBranchesScreen','ReviewPanel','BranchQuery'],
    ['newChat/NewChatBranchScreen','TaskContext','TaskQuery'],
    ['settings/ScheduledTaskPickers','SettingsTaskEditor','GitInput']
  ]){
    const input=page(candidate+'.ets')
    const route=native(screen+'.tsx')
    assert.match(route,/limit: PAGE_SIZE/)
    assert.match(input,/['"]vcs.listRefs['"]/)
    const template=new RegExp('const input:\\s*'+model+'\\s*=\\s*\\{([^}]+)\\}','g')
    const hits=[...input.matchAll(template)]
    assert.equal(hits.length,1,model)
    compare(screen,number(route,/const PAGE_SIZE = (\d+);/g),Number(hits[0][1].match(/limit:\s*(\d+)/)?.[1]??0))
    if(screen.startsWith('thread/'))compare('branch kind',route.includes('refKind: "local"'),/refKind:\s*'local'/.test(hits[0][1]))
  }
  const cap=number(native('files/FilesScreen.tsx'),/const SEARCH_LIMIT = (\d+);/g)
  compare('file search',cap,number(page('Workspace.ets'),/const payload:\s*FileSearchQuery\s*=[^\n]*limit:\s*(\d+)/g))
  const usage=join(android,'apps/mobile/src/features/usage/UsageRouteScreen.tsx')
  const original=readFileSync(usage,'utf8')
  const layout=page('Usage.ets')
  const ref=key=>number(original,new RegExp('const '+key+' = (\\d+);','g'))
  const heights=layout.match(/\.height\(this.wideUsage \? (\d+) : (\d+)\).*?id\('usage-chart'\)/)
  if(!heights)throw Error('missing usage chart')
  const width=number(layout,/this\.wideUsage = Number\(area\.width\) >= (\d+)/g)
  for(const w of [320,ref('WIDE_WIDTH')-1,ref('WIDE_WIDTH'),810,1200]){
    compare('height '+w,w>=ref('WIDE_WIDTH')?ref('WIDE_CHART_HEIGHT'):ref('CHART_HEIGHT'),Number(heights[w>=width?1:2]))
  }
  compare('usage max width',ref('MAX_CONTENT_WIDTH'),number(layout,/\.constraintSize\(\{maxWidth:(\d+)\}\)\.height\('100%'\)/g))
  console.log('Page checks',count,'differences',failed)
  process.exitCode=failed?1:0
}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
