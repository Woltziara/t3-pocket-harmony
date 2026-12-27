import test from 'node:test'
import assert from 'node:assert/strict'
import * as w from '../entry/src/main/ets/Wire.ts'

test('only TLS roots with an explicit pairing fragment',()=>{
 for (const input of ['http://example.org/pair#token=x','https://x@y/pair#token=a','https://a/pair#token=','https://a:44/foo/pair#token=x','https://a/?token=x']) {
  assert.throws(()=>w.pairing(input))
 }
 const p=w.pairing(' https://studio.example:443/pair#token=one%2Btwo ')
 assert.equal(p.origin,'https://studio.example:443')
 assert.equal(new URLSearchParams(w.exchange(p.code)).get('subject_token'),'one+two')
})
test('thread status, archived and project filters',()=>{
 const projects=[{title:'Travel',id:'p'},{title:'Design',id:'q'}]
 const threads=['completed','waiting','running','failed','idle'].map((status,i)=>({title:'Report '+i,id:String(i),updatedAt:String(i),projectId:i===4?'q':'p',status}))
 threads[3].archivedAt='today'
 assert.deepEqual(w.visible({projects,threads},'','').map(t=>t.id),['1','2','4','0'])
 assert.deepEqual(w.visible({projects,threads},'p','REPORT 2').map(t=>t.id),['2'])
 assert.deepEqual(w.visible({projects,threads},'','design').map(t=>t.id),['4'])
})
test('history rejects a different thread and never displays internal events',()=>{
 const items=['user_message','reasoning','assistant_message','tool'].map(type=>({item:{type,text:type}}))
 assert.throws(()=>w.messages({items,threadId:'b'},'a'))
 assert.deepEqual(w.messages({projection:{visibleTurnItems:items}},'a').map(m=>m.type),['user_message','assistant_message'])
})
test('Steer targets active execution without requesting queueing; unknown acknowledgements fail',()=>{
 assert.throws(()=>w.sendText('a','c','m',' ',false))
 for(const activeRunId of ['', 'run-1']) {
  const {payload}=JSON.parse(w.frame(w.sendText('a','c','m','check',activeRunId)))
  assert.equal(payload.threadId,'a')
  assert.equal(payload.deliveryIntent,'steer')
  assert.deepEqual(payload.dispatchMode, activeRunId ? {type:'steer_active',targetRunId:activeRunId} : {type:'start_immediately'})
 }
 for(const requestId of ['1','2']) for(const _tag of ['Failure','Success']) for(const value of [{},{sequence:0}]) {
  const data=JSON.stringify({_tag:'Exit',requestId,exit:{_tag,value}})
  assert.equal(w.receipt(data)==='ok',requestId==='1'&&_tag==='Success'&&value.sequence===0)
 }
})
