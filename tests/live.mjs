import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {randomUUID as uuid} from 'node:crypto'
import {existsSync, mkdtempSync} from 'node:fs'
import * as w from '../entry/src/main/ets/Wire.ts'
const home = process.env.HOME
const base = process.env.POCKET_TEST_BASE || process.cwd()+'/.local/home/.t3'
const sample = process.env.POCKET_TEST_SAMPLE || process.cwd()+'/.local/sample'
assert(base.startsWith(process.cwd()+'/.local/') && sample.startsWith(process.cwd()+'/.local/'),
 'Use only a project-local isolated T3 profile and sample')
const host='http://127.0.0.1:45819'
const {credential}=JSON.parse(execFileSync(home+'/.t3/bin/t3',['auth','pairing','create','--base-dir',base,'--scope','orchestration:read','--scope','orchestration:operate','--scope','filesystem:read','--json'],{stdio:['ignore','pipe','ignore']}))
const res=await fetch(host+'/oauth/token',{method:'POST',body:w.exchange(credential),headers:{'content-type':'application/x-www-form-urlencoded'}})
assert.equal(res.status,200)
const grant=await res.json()
assert.equal(grant.token_type,'Bearer')
const headers={'x-t3-orchestration-protocol':'2',authorization:'Bearer '+grant.access_token}
async function read(path){
 const r=await fetch(host+path,{headers})
 assert.equal(r.status,200)
 return await r.json()
}
const shell=await read(w.shellPath)
console.log('Paired. Project count',shell.projects.length)
const project=shell.projects.find(p=>p.workspaceRoot===sample)
assert(project,'Use only the isolated sample folder')
const newFolder = mkdtempSync(sample + '/project-')
const newProjectId = uuid()
const newProject = w.projectCreate(newProjectId, uuid(), newFolder + '/', '')
const postProject = command => fetch(host+'/api/projects/mutate', {
 method:'POST', headers:{...headers, 'content-type':'application/json'}, body:JSON.stringify(command)
})
const added = await postProject(newProject)
assert.equal(added.status,200)
assert.equal((await added.json()).id,newProjectId)
assert((await read(w.shellPath)).projects.some(p => p.id === newProjectId && p.workspaceRoot === newFolder))
const missingFolder = newFolder + '/missing'
const missing = await postProject(w.projectCreate(uuid(),uuid(),missingFolder,'Missing test directory'))
assert(!missing.ok && !existsSync(missingFolder))
console.log('Existing Mac folder attached as a project; missing folder was not created')
const id=uuid()
async function dispatch(cmd,upload=false){
 const r=await fetch(host+'/api/auth/websocket-ticket',{method:'POST',headers})
 assert.equal(r.status,200)
 const {ticket}=await r.json()
 const ws=new WebSocket('ws://127.0.0.1:45819/ws?orchestrationProtocol=2&wsTicket='+encodeURIComponent(ticket))
 return await new Promise((resolve,reject)=>{
  const timer=setTimeout(()=>{ws.close();reject(Error('no receipt'))},8000)
  ws.onopen=()=>ws.send(upload?w.uploadFrame(cmd):w.frame(cmd))
  ws.onmessage=({data})=>{
    const v=upload && JSON.parse(data).exit?.value?.attachmentId?'ok':w.receipt(data)
    if (!v) return
    clearTimeout(timer);ws.close()
    if (v==='ok') resolve(JSON.parse(data).exit.value)
    else reject(Error('server rejected '+cmd.type))
  }
 })
}
async function readSocket(frame) {
 const auth = await fetch(host+'/api/auth/websocket-ticket', {method:'POST', headers})
 assert.equal(auth.status,200)
 const {ticket} = await auth.json()
 return await new Promise((resolve,reject) => {
  const ws = new WebSocket('ws://127.0.0.1:45819/ws?orchestrationProtocol=2&wsTicket='+encodeURIComponent(ticket))
  const timer = setTimeout(() => {ws.close();reject(Error('no response'))},8000)
  ws.onopen = () => ws.send(frame)
  ws.onmessage = ({data}) => {
   const reply = JSON.parse(data)
   if (reply._tag !== 'Exit' || reply.requestId !== '1') return
   clearTimeout(timer)
   ws.close()
   if (reply.exit?._tag !== 'Success') reject(Error('read was rejected'))
   else resolve(reply.exit.value)
  }
 })
}
const folders = await readSocket(w.browseFrame(sample))
assert.equal(folders.parentPath, sample)
assert(folders.entries.some(folder => folder.fullPath === newFolder))
const homeFolders = await readSocket(w.browseFrame('~/'))
assert(homeFolders.parentPath.startsWith('/') && Array.isArray(homeFolders.entries))
const childPath = newFolder+'/new-project'
const child = await postProject(w.projectCreate(uuid(),uuid(),childPath,'',true))
assert.equal(child.status,200)
assert(existsSync(childPath))
assert((await readSocket(w.browseFrame(newFolder))).entries.some(folder => folder.fullPath === childPath))
console.log('Directory picker listed existing folders and read back a newly created project folder')
const gateway = await readSocket(w.mcpGatewayFrame())
assert.equal(typeof gateway.enabled,'boolean')
assert(Array.isArray(gateway.servers))
console.log('MCP gateway status read with the existing orchestration scopes')

await dispatch(w.createThread(id,uuid(),newProjectId,'Pocket isolated check',{instanceId:'codex',model:'gpt-5.4'}))
const t=(await read(w.shellPath)).threads.find(x=>x.id===id)
assert.equal(t?.projectId,newProjectId)
console.log('Thread created in the newly added project', t.status)
const cmd=w.sendText(id,uuid(),uuid(),'T3 Pocket local test')
delete cmd.deliveryIntent
cmd.dispatchMode.type='defer_start'
const image=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a6ecAAAAASUVORK5CYII=','base64')
const info={type:'image',name:'screen.png',mimeType:'image/png',sizeBytes:image.length}
const upload=await dispatch(info,true)
assert(upload.relativeUrl.startsWith('/api/attachments/upload/'))
const sent=await fetch(host+upload.relativeUrl,{method:'POST',body:image,headers:{'content-type':'image/png'}})
assert.equal(sent.status,204)
cmd.attachments.push({...info,id:upload.attachmentId})
await dispatch(cmd)
const history=await read(w.historyPath(id,false))
const bounded=await read(w.historyPath(id,true))
console.log('Read', w.messages(history,id).length, w.messages(bounded,id).length)
assert(w.messages(history,id).some(m=>m.text===cmd.text))

const saved=w.messages(bounded,id)[0].attachments[0]
assert(saved.id && !saved.id.startsWith("pending-"))
assert.equal(saved.sizeBytes,info.sizeBytes)
assert.equal(saved.mimeType,info.mimeType)
console.log('Image upload and dispatch verified')
