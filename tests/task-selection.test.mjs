import test from 'node:test'
import assert from 'node:assert/strict'
import {taskProjects, taskStudioName} from '../entry/src/main/ets/pages/TaskSelection.ts'

const projects = [
  {id:'one',title:'Demo',workspaceRoot:'/work/release'},
  {id:'two',title:'Demo',workspaceRoot:'/work/staging'},
  {id:'old',title:'Demo',workspaceRoot:'/work/release',archivedAt:'yesterday'},
  {id:'three',title:'独立项目'}
]

test('search distinguishes same-name projects by path and excludes archived rows', () => {
  assert.deepEqual(taskProjects(projects,'  /work/releasE  '), [projects[0]])
  assert.deepEqual(taskProjects(projects,'staging'), [projects[1]])
  assert.deepEqual(taskProjects(projects,'项目'), [projects[3]])
  assert.deepEqual(taskProjects(projects,'   '), [projects[0],projects[1],projects[3]])
  assert.deepEqual(taskProjects(projects,'demo unmatched'), [])
})

test('a refresh removes unavailable choices even for the same search', () => {
  const remaining = projects.slice(1)
  assert.deepEqual(taskProjects(remaining,'release'), [])
  assert.deepEqual(taskProjects(remaining,'Demo'), [projects[1]])
})

test('same origin connections are distinguishable without displaying workspace keys', () => {
  const studios = [
    {key:'key-a', origin:'https://one.example'},
    {key:'key-b', origin:'https://one.example'},
    {key:'key-c', origin:'https://two.example'}
  ]
  assert.deepEqual(studios.map(row=>taskStudioName(studios,row)),
    ['https://one.example · 1','https://one.example · 2','https://two.example'])
})

test('Android project search folds accents and punctuation within each individual field', () => {
  const project = {id:'four',title:'Łódź Café',workspaceRoot:'/work/Leo’s'}
  assert.deepEqual(taskProjects([project],'lodz cafe'),[project])
  assert.deepEqual(taskProjects([project],"leo's"),[project])
  assert.deepEqual(taskProjects([project],'cafe /work'),[])
})

if (process.env.TASK_ANDROID_SOURCE) {
  test('frozen Android filterProjectScopes agrees on independent single-workspace scopes', async () => {
    const {readFileSync} = await import('node:fs')
    const {stripTypeScriptTypes} = await import('node:module')
    const android = path => readFileSync(process.env.TASK_ANDROID_SOURCE+'/'+path,'utf8')
    const selection = android('apps/mobile/src/features/threads/new-task-project-selection.ts')
    const path = android('packages/shared/src/path.ts')
    const fold = path.slice(path.indexOf('const LATIN_FOLDS'),path.indexOf('/** Lowercases and folds accented'))
    const filter = selection.slice(selection.indexOf('export function filterProjectScopes'),selection.indexOf('// Cached configuration'))
    const original = Function(stripTypeScriptTypes((fold + filter).replaceAll('export ',''))+'\nreturn filterProjectScopes')()
    const open = projects.filter(row=>!row.archivedAt).concat([{id:'demo',title:'São João',workspaceRoot:'/repo/Me’s'}])
    const scopes = open.map(project=>({title:project.title,projects:[{workspaceRoot:'',...project}]}))
    for(const query of ['demo','staging','  /WorK/RELEASE ','项目','sao joao',"me's",'demo /work','','invalid']) {
      assert.deepEqual(taskProjects(open,query),original(scopes,query).map(scope=>open.find(row=>row.id===scope.projects[0].id)),query)
    }
  })
}
