import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {randomUUID as uuid} from 'node:crypto'
import {existsSync, mkdtempSync, writeFileSync} from 'node:fs'
import * as w from '../entry/src/main/ets/Wire.ts'
const home = process.env.HOME
const base = process.env.POCKET_TEST_BASE || process.cwd()+'/.local/home/.t3'
const sample = process.env.POCKET_TEST_SAMPLE || process.cwd()+'/.local/sample'
assert(base.startsWith(process.cwd()+'/.local/') && sample.startsWith(process.cwd()+'/.local/'),
 'Use only a project-local isolated T3 profile and sample')
const host='http://127.0.0.1:45819'
const descriptor = await fetch(host+'/.well-known/t3/environment').then(r=>r.json())
assert.equal(w.verifiedEnvironment(descriptor).orchestrationProtocolVersion,2)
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
assert(Number.isSafeInteger(shell.snapshotSequence) && shell.eventLogId)
async function firstStream(method, payload, predicate, action) {
 const auth = await fetch(host+'/api/auth/websocket-ticket',{method:'POST',headers})
 assert.equal(auth.status,200)
 const {ticket}=await auth.json()
 const ws=new WebSocket('ws://127.0.0.1:45819/ws?orchestrationProtocol=2&wsTicket='+encodeURIComponent(ticket))
 return await new Promise((resolve,reject)=>{
  const finish = (error, value) => {
   clearTimeout(timer)
   if (ws.readyState === WebSocket.OPEN) ws.send(w.streamControl('Interrupt'))
   ws.close()
   if (error) reject(error)
   else resolve(value)
  }
  const timer=setTimeout(()=>finish(Error('stream timeout: '+method)),8000)
  ws.onopen=()=>ws.send(w.rpcFrame(method,payload))
  ws.onerror=()=>finish(Error('stream socket failed: '+method))
  ws.onmessage=async ({data})=>{
   const f=JSON.parse(data)
   if(f.requestId!=='1') return
   if(f._tag==='Exit') return finish(Error('stream closed: '+method))
   if(f._tag!=='Chunk') return
   ws.send(w.streamControl('Ack'))
   try {
    for (const value of f.values) {
     if (predicate(value)) return finish(undefined,value)
     if (value.kind === 'synchronized' && action) {
      const next = action
      action = undefined
      await next()
     }
    }
   } catch (error) { finish(error) }
  }
 })
}
await firstStream('orchestration.subscribeShell',
 {afterSequence:shell.snapshotSequence,eventLogId:shell.eventLogId,requestCompletionMarker:true},
 value=>value.kind==='synchronized' && (!value.eventLogId || value.eventLogId===shell.eventLogId))
const workflows = await firstStream('workflows.subscribe',{},value=>Array.isArray(value.runs) && Array.isArray(value.questions))
console.log('Shell cursor and Workflow subscription acknowledged; Workflow runs',workflows.runs.length)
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
async function readSocket(frame,rpcHeaders=headers) {
 const auth = await fetch(host+'/api/auth/websocket-ticket', {method:'POST', headers:rpcHeaders})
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
const config = await readSocket(w.rpcFrame('server.getConfig',{}))
assert.equal(config.environment.environmentId,descriptor.environmentId)
assert(Array.isArray(config.providers))
console.log('Studio catalog scope and environment identity verified')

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
assert(Number.isSafeInteger(bounded.snapshotSequence))
assert.equal(bounded.eventLogId,shell.eventLogId)
const queued = w.sendText(id,uuid(),uuid(),'Another isolated test')
delete queued.deliveryIntent
queued.dispatchMode.type='defer_start'
const observed = await firstStream('orchestration.subscribeThread',
 {threadId:id,afterSequence:bounded.snapshotSequence,eventLogId:bounded.eventLogId,requestCompletionMarker:true},
 value=>value.kind==='event' && value.event.threadId===id &&
  value.event.type==='message.updated' && value.event.payload.id===queued.messageId,
 ()=>dispatch(queued))
assert(observed.sequence > bounded.snapshotSequence)
const replay = await firstStream('orchestration.subscribeThread',
 {threadId:id,afterSequence:bounded.snapshotSequence,eventLogId:bounded.eventLogId,requestCompletionMarker:true},
 value=>value.kind==='event' && value.event.type==='message.updated' && value.event.payload.id===queued.messageId)
assert.equal(replay.sequence,observed.sequence)
const after = await read(w.historyPath(id,true))
assert(w.localUserMessages(after,id,w.timeline(after,id)).includes(queued.messageId))
assert(!w.localUserMessages(after,'other-thread',[]).includes(queued.messageId))
console.log('Thread subscription observed a real message update and bounded history converged')
assert(w.messages(history,id).some(m=>m.text===cmd.text))

const saved=w.messages(bounded,id)[0].attachments[0]
assert(saved.id && !saved.id.startsWith("pending-"))
assert.equal(saved.sizeBytes,info.sizeBytes)
assert.equal(saved.mimeType,info.mimeType)
console.log('Image upload and dispatch verified')

const note = Buffer.from('# Fixture\nRead via the isolated project.\n')
writeFileSync(newFolder+'/note.md',note)
const listed = await readSocket(w.rpcFrame('projects.listEntries',{cwd:newFolder}))
assert(listed.entries.some(entry=>entry.path==='note.md'))
const content = await readSocket(w.rpcFrame('projects.readFile',{cwd:newFolder,relativePath:'note.md'}))
assert.equal(content.contents,note.toString())
await assert.rejects(readSocket(w.rpcFrame('projects.readFile',{cwd:newFolder,relativePath:'missing.md'})))
console.log('Studio project file directory, text read and missing-file rejection verified')

const fileInfo={type:'file',name:'note.md',mimeType:'text/markdown',sizeBytes:note.length}
const fileGrant=await dispatch(fileInfo,true)
const fileUploaded=await fetch(host+fileGrant.relativeUrl,{method:'POST',body:note,headers:{'content-type':fileInfo.mimeType}})
assert.equal(fileUploaded.status,204)
const fileMessage=w.sendText(id,uuid(),uuid(),'File attachment integration fixture')
delete fileMessage.deliveryIntent
fileMessage.dispatchMode.type='defer_start'
fileMessage.attachments.push({...fileInfo,id:fileGrant.attachmentId})
await dispatch(fileMessage)
const withFile=await read(w.historyPath(id,true))
const storedFile = withFile.projection.messages.find(row=>row.id===fileMessage.messageId)?.attachments[0]
assert.equal(storedFile?.type,'file')
assert.equal(storedFile.name,fileInfo.name)
assert.equal(storedFile.sizeBytes,fileInfo.sizeBytes)
assert(storedFile.id && !storedFile.id.startsWith('pending-'))
const signedFile = await readSocket(w.rpcFrame('assets.createUrl',{resource:{_tag:'attachment',
 attachmentId:storedFile.id,fileName:storedFile.name,mimeType:storedFile.mimeType}}))
assert(signedFile.relativeUrl.startsWith('/api/assets/'))
const downloaded=await fetch(host+signedFile.relativeUrl)
assert.equal(downloaded.status,200)
assert.deepEqual(Buffer.from(await downloaded.arrayBuffer()),note)
await assert.rejects(readSocket(w.rpcFrame('workflows.get',{runId:uuid()})))
await assert.rejects(dispatch({type:'runtime-request.respond',commandId:uuid(),threadId:id,requestId:uuid(),decision:'decline'}))
console.log('File attachment, absent Workflow and expired or unknown approval rejection verified')

await dispatch({type:'thread.archive',commandId:uuid(),threadId:id})
const archived = await readSocket(w.rpcFrame('orchestration.getArchivedShellSnapshot',{compactShell:false}))
assert(archived.threads.some(row=>row.id===id && row.archivedAt))
assert(!(await read(w.shellPath)).threads.some(row=>row.id===id))
await dispatch({type:'thread.unarchive',commandId:uuid(),threadId:id})
assert((await read(w.shellPath)).threads.some(row=>row.id===id && !row.archivedAt))
console.log('Studio archive showed the thread and restored it to its active list')

const readOnly = JSON.parse(execFileSync(home+'/.t3/bin/t3',['auth','pairing','create','--base-dir',base,
 '--scope','orchestration:read','--json'],{stdio:['ignore','pipe','ignore']}))
const readOnlyGrant = await fetch(host+'/oauth/token',{method:'POST',body:w.exchange(readOnly.credential),
 headers:{'content-type':'application/x-www-form-urlencoded'}}).then(response=>response.json())
const readOnlyHeaders={...headers,authorization:'Bearer '+readOnlyGrant.access_token}
assert.equal((await fetch(host+w.shellPath,{headers:readOnlyHeaders})).status,200)
const protectedId=uuid()
await assert.rejects(readSocket(w.frame(w.createThread(protectedId,uuid(),newProjectId,'Read-only rejection',
 {instanceId:'codex',model:'gpt-5.4'})),readOnlyHeaders))
assert(!(await read(w.shellPath)).threads.some(row=>row.id===protectedId))
console.log('Read-only pairing could read the shell and the server refused a write')

if (process.env.POCKET_TEST_SECOND === '1') {
 const other='http://127.0.0.1:45821'
 const otherDescriptor=await fetch(other+'/.well-known/t3/environment').then(r=>r.json())
 assert.notEqual(otherDescriptor.environmentId,descriptor.environmentId)
 assert.throws(()=>w.verifiedEnvironment(otherDescriptor,descriptor.environmentId))
 const foreign=await fetch(other+w.shellPath,{headers})
 assert([401,403].includes(foreign.status))
 const otherBase=process.cwd()+'/.local/other/home/.t3'
 const otherPair=JSON.parse(execFileSync(home+'/.t3/bin/t3',['auth','pairing','create','--base-dir',otherBase,
  '--scope','orchestration:read','--json'],{stdio:['ignore','pipe','ignore']}))
 const otherGrant=await fetch(other+'/oauth/token',{method:'POST',body:w.exchange(otherPair.credential),
  headers:{'content-type':'application/x-www-form-urlencoded'}}).then(response=>response.json())
 const otherShell=await fetch(other+w.shellPath,{headers:{...headers,authorization:'Bearer '+otherGrant.access_token}}).then(r=>r.json())
 assert(Array.isArray(otherShell.threads))
 assert(!otherShell.threads.some(row=>row.id===id))
 const missing=await fetch(host+w.shellPath,{headers:{...headers,authorization:'Bearer invalid-fixture'}})
 assert([401,403].includes(missing.status))
 console.log('Second isolated Studio rejected a foreign environment credential; invalid credential rejected')
}
