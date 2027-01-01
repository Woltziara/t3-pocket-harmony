import { listRequest,mergeOptions,toggleFilter,repoSummary,patchLines } from '../entry/src/main/ets/pages/ReviewData.ts'
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { sourceRef, checkDetail, reviewQuery, commentPage, patchFiles, itemText } from '../entry/src/main/ets/pages/ReviewData.ts'

const pr = { projectId:'p', repository:'org/repo', number:54, host:'forge.test' }
const issue = { projectId:'p', scope:'org/repo', key:'3', tracker:'github', host:'forge.test' }

test('keep the selected host and project, exclude untrusted list fields', () => {
  assert.deepEqual(sourceRef({...pr,title:'ignored',query:'wrong'},'p'),pr)
  assert.deepEqual(sourceRef({...issue,number:5},'p'),issue)
  assert.throws(() => sourceRef(pr,'other'))
  assert.throws(() => sourceRef({...pr,number:1.1},'p'))
  assert.throws(() => sourceRef({...issue,tracker:''},'p'))
  for (const ref of [pr,issue]) {
    const detail = {...ref,title:'correct'}
    checkDetail(ref,detail)
    assert.throws(() => checkDetail(ref,{...detail,projectId:'other'}))
    assert.throws(() => checkDetail(ref,{...detail,scope:'different',repository:'different'}))
  }
  assert.throws(() => checkDetail(issue,{...issue,title:'bad',host:'other'}))
})

test('diff, review and issue reads use independent inputs', () => {
  assert.deepEqual(reviewQuery(pr,'c','t'),{...pr,cursor:'c',threadId:'t'})
  assert.deepEqual(reviewQuery(pr,'','','',' a b '),{...pr,path:' a b '})
  assert.deepEqual(reviewQuery(pr,'','','  '),pr)
  assert.equal(reviewQuery(pr,'','','x'.repeat(200)).query.length,100)
  assert.deepEqual(reviewQuery(issue,'older'),{...issue,cursor:'older'})
})

test('comment direction and overlap across pages', () => {
  const current = [{id:'a'},{id:'b'}]
  assert.deepEqual(commentPage(current,[{id:'0'},{id:'a'}],true).map(v => v.id),['0','a','b'])
  assert.deepEqual(commentPage(current,[{id:'b'},{id:'c'}],false).map(v => v.id),['a','b','c'])
  assert.equal(current.length,2)
  assert.equal(itemText({login:'tester'}),'tester')
})

test('files preserve Git paths, hunk lines, removed files and original patches', () => {
  const added = 'diff --git a/x y b/x y\n--- /dev/null\n+++ b/x y\n@@ -0 +1 @@\n+++ b/wrong\n'
  const removed = 'diff --git a/t b/t\n--- a/t\n+++ /dev/null\n@@ -1 +0 @@\n-a\n'
  const quoted = 'diff --git a/x b/x\n--- a/x\n+++ "b/\\346\\226\\207"\n@@ -1 +1 @@\n+a\n'
  const files = patchFiles(added + removed + quoted)
  assert.deepEqual(files.map(f => f.path),['x y','t','文'])
  assert.deepEqual(files.map(f => f.patch),[added,removed,quoted])
  assert.deepEqual(patchFiles(''),[])
})

test('known read tags are separated from review commands and stale results are rejected', () => {
  const panel = readFileSync(new URL('../entry/src/main/ets/pages/ReviewPanel.ets',import.meta.url),'utf8')
  const methods = [...panel.matchAll(/'((?:issues|pullRequests|vcs|review)\.[a-zA-Z]+)'/g)].map(hit => hit[1])
  assert.deepEqual([...new Set(methods)].sort(),['issues.candidates','issues.comments','issues.detail',
    'pullRequests.activity','pullRequests.detail','pullRequests.labelCandidates','pullRequests.reviewGuide',
    'pullRequests.reviewerCandidates','pullRequests.threadComments','review.getDiffPreview','vcs.listRefs','vcs.refreshStatus'].sort())
  const actions = readFileSync(new URL('../entry/src/main/ets/pages/ReviewActions.ts',import.meta.url),'utf8')
  const commands = [...actions.matchAll(/'((?:issues|pullRequests|vcs)\.[a-zA-Z]+)'/g)].map(hit => hit[1])
  assert.deepEqual([...new Set(commands)].sort(),[
    'issues.comment','issues.setState','issues.update','pullRequests.comment',
    'pullRequests.generateReviewGuide','pullRequests.replyToThread','pullRequests.requestReviewers',
    'pullRequests.runAction','pullRequests.setLabels','pullRequests.setThreadResolution',
    'pullRequests.submitReview','pullRequests.update','vcs.createRef','vcs.switchRef'
  ].sort())
  assert.match(panel,/scopes\.includes\('source-control:write'\)/)
  assert.match(panel,/studioPrDiff\(this\.session,reviewQuery/)
  assert.equal((panel.match(/if \(generation !== this\.revision\) return/g) || []).length,3)
})

test('author and assignee selection write back distinct filter shapes and keep cursors', () => {
  const labels = ['one','two']
  const cursors = {forge:'next'}
  assert.deepEqual(listRequest(true,'p','open','  fix  ',labels,'dev',cursors),{
    projectId:'p',state:'open',limit:30,query:'fix',cursors,
    filters:{labels:[['one'],['two']],author:'dev'}
  })
  assert.deepEqual(listRequest(false,'p','closed','',labels,'dev'),{
    projectId:'p',state:'closed',limit:50,labels,assignee:'dev'
  })
  assert.deepEqual(listRequest(true,'p','all','',[],''),{projectId:'p',state:'all',limit:30})
  assert.deepEqual(toggleFilter(['one'],'two',false,1),['two'])
  assert.deepEqual(toggleFilter(labels,'one',true,2),['two'])
  assert.deepEqual(toggleFilter(labels,'three',true,2),labels)
  assert.deepEqual(mergeOptions(['dev'],[{login:'dev'},{login:'other',name:'Full Name'}],true),['dev','other'])
  assert.deepEqual(mergeOptions(['one'],[{name:'two'},{name:'one'}],false),labels)
})

test('hunk mapping tracks left and right independently and restarts at each range', () => {
  const patch = '--- a/file\n+++ b/file\n@@ -4,2 +7,2 @@\n-old\n+new\n same\n\\ No newline at end of file\n@@ -20 +23 @@\n+x'
  assert.deepEqual(patchLines(patch).map(v => [v.oldLine,v.newLine]),[
    [0,0],[0,0],[0,0],[4,0],[0,7],[5,8],[0,0],[0,0],[0,23]
  ])
})

test('Git status distinguishes no repository, detached head, upstream counts and omitted files', () => {
  const status = {isRepo:true,hasWorkingTreeChanges:true,headSha:'abcdef0123456',hasUpstream:true,
    aheadCount:3,behindCount:2,workingTree:{insertions:8,deletions:4,files:[],fileCount:5,filesOmitted:true},
    pr:{number:17,title:'linked',state:'open'}}
  const summary = repoSummary(status).join(' ')
  assert.match(summary,/HEAD.*abcdef01.*3.*2.*5.*\+8.*−4.*#17 linked/)
  assert.equal(repoSummary({isRepo:false}).length,1)
  assert.doesNotMatch(repoSummary({...status,hasUpstream:false}).join(' '),/领先/)
})

test('workspace opens the selected ref, nested back handler and filter results', () => {
  const workspace = readFileSync(new URL('../entry/src/main/ets/pages/Workspace.ets',import.meta.url),'utf8')
  const picker = readFileSync(new URL('../entry/src/main/ets/pages/ReviewFilters.ets',import.meta.url),'utf8')
  assert.match(workspace,/ReviewPanel\(\{session:this.session,projectId:this.reviewProjectId,source:this.reviewSource/)
  assert.match(workspace,/this.reviewSource = JSON.stringify\(row\)/)
  assert.match(workspace,/this.reviewBack\(\)/)
  assert.match(workspace,/listRequest\(mode === 'pr'/)
  assert.match(picker,/pullRequests\.filterOptions/)
  assert.match(picker,/issues\.candidates/)
  assert.match(picker,/generation !== this.revision/)
})

test('root project tabs omit unselected project, preserve exact row scope and reject foreign projects',()=>{
  for (const pr of [true,false]) {
    assert.equal('projectId' in listRequest(pr,'','open','',[],''),false)
    assert.equal(listRequest(pr,'p1','open','',[],'').projectId,'p1')
  }
  const workspace = readFileSync(new URL('../entry/src/main/ets/pages/Workspace.ets',import.meta.url),'utf8')
  const method = workspace.slice(workspace.indexOf('  knownSource(id:'), workspace.indexOf('  selectScope('))
  const verify = new Function('return function'+method.replace('  knownSource(id:string):boolean',' (id)').replace('(row:Project)','row'))()
  const state = {project:{id:'p1'},projects:[{id:'p0'},{id:'p1'}],allSources:true}
  assert.equal(verify.call(state,'p0'),true)
  assert.equal(verify.call(state,'p2'),false)
  assert.equal(verify.call(state,''),false)
  state.allSources=false
  assert.equal(verify.call(state,'p0'),false)
  assert.equal(verify.call(state,'p1'),true)
  assert.match(workspace,/this.reviewProjectId = row.projectId/)
  assert.match(workspace,/entry.projectId === row.projectId && entry.tracker === row.tracker/)
})
