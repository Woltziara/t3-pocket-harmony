import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import { stripTypeScriptTypes } from 'node:module'
import { viewerEndpoint } from '../entry/src/main/ets/pages/PreviewProtocol.ts'
import * as wire from '../entry/src/main/ets/pages/DeviceStreamProtocol.ts'

test('device paths retain the paired authority, selected host and media ticket',()=>{
  const shot=viewerEndpoint('https://a.test:8133','thread',{hostId:'B & C',deviceId:'em:2',ios:true},'a+#')
  const suffix='hostId=B%20%26%20C&wsTicket=a%2B%23'
  assert.equal(wire.streamPath(shot,'em:2',true,true),'https://a.test:8133/api/device-hub/vendor/serve-sim/helper/em%3A2/stream.avcc?'+suffix)
  assert.equal(wire.streamPath(shot,'em:2',true,false),'wss://a.test:8133/api/device-hub/vendor/serve-sim/helper/ws?device=em%3A2&'+suffix)
  assert.equal(wire.streamPath(shot.replace('serve-sim','serve-emu'),'em:2',false,false),
    'wss://a.test:8133/api/device-hub/vendor/serve-emu/ws?device=em%3A2&frame-meta=1&'+suffix)
  for(const id of ['..','a/b','a\\b','']) assert.throws(()=>wire.streamPath(shot,id,true,true))
})
test('AVCC framing survives every split and terminates on lease end',()=>{
  const source=Uint8Array.of(0,0,0,3,1,41,42,0,0,0,2,2,43,0,0,0,1,7)
  for(let i=0;i<=source.length;i++){
    const packets=new wire.DevicePackets()
    const list=packets.push(source.slice(0,i)).concat(packets.push(source.slice(i)))
    assert.deepEqual(list.map(p=>[p.tag,...p.data]),[[1,41,42],[2,43],[7]])
  }
  assert.throws(()=>new wire.DevicePackets().push(Uint8Array.of(255,255,255,255)))
})
test('framebuffer rotation and its inverse preserve the displayed touch',()=>{
  const screen={width:390,height:844,orientation:'portrait'}
  const expected=[[.25,.75],[.75,.75],[.75,.25],[.25,.25]]
  for(let i=0;i<4;i++){
    const angle=wire.deviceRotation(screen,true)
    const p=wire.rawDevicePoint(.25,.75,angle)
    assert.deepEqual([p.x,p.y],expected[i])
    assert.equal(wire.deviceRotation(screen,false),0)
    assert.equal(wire.deviceRotation({...screen,width:844,height:390},true),0)
    screen.orientation=wire.nextDirection(screen)
  }
  assert.equal(screen.orientation,'portrait')
})

test('host AVCC decoder configuration and length-prefixed packets become Annex B',()=>{
  const codec=new wire.DeviceH264()
  assert.deepEqual(codec.parse(3,Uint8Array.of(0,1,65)),[])
  const config=Uint8Array.of(1,66,0,31,253,225,0,4,103,66,0,31,1,0,2,104,6)
  const packets=codec.parse(1,config)
  assert.deepEqual([...packets[0].bytes],[0,0,0,1,103,66,0,31,0,0,0,1,104,6])
  assert.deepEqual(codec.parse(3,Uint8Array.of(0,1,65)),[])
  const sample=codec.parse(2,Uint8Array.of(0,1,6,0,2,101,22))[0]
  assert.equal(sample.kind,2)
  assert.deepEqual([...sample.bytes],[0,0,0,1,6,0,0,0,1,101,22])
  assert.equal(codec.parse(3,Uint8Array.of(0,1,65))[0].kind,3)
  assert.throws(()=>codec.parse(2,Uint8Array.of(0,5,1)))
  assert.throws(()=>codec.parse(1,config.slice(0,8)))
})

test('Android video excludes frame metadata, holds delta until IDR and handles detached parameters',()=>{
  const codec=new wire.DeviceH264()
  const parameters=Uint8Array.of(0,0,0,1,103,66,0,31,0,0,0,1,104,6)
  assert.deepEqual(codec.parse(0,parameters),[])
  assert.deepEqual(codec.parse(0,Uint8Array.of(0,0,1,65)),[])
  const key=Uint8Array.of(0,0,1,101)
  const chunks=codec.parse(0,Uint8Array.of(83,69,77,85,1,1,...new Array(10).fill(0),...key))
  assert.deepEqual(chunks,[{kind:1,bytes:parameters},{kind:2,bytes:key}])
  assert.equal(codec.parse(0,Uint8Array.of(0,0,1,65))[0].kind,3)
})

function fakeChannel(sim,scopes) {
  const sockets=[], requests=[], messages=[], input=[], failures=[], pictures=[]
  const source=readFileSync('entry/src/main/ets/pages/DeviceStreamChannel.ets','utf8')
    .replace(/^import .*$/gm,'').replace('export class','class')
  const sandbox={
    ...wire,viewerEndpoint,previewTicket:async()=> 'demo',sessionPermissions:async()=>scopes,
    webSocket:{createWebSocket(){
      const socket={on(name,fn){this[name+'Event']=fn},async send(data){messages.push(data);return true},
        async connect(url){this.url=url;this.openEvent();return true},async close(){}}
      sockets.push(socket)
      return socket
    }},
    util:{TextDecoder:{create:()=>({decodeToString:b=>new TextDecoder().decode(b)})},
      TextEncoder:{create:()=>({encodeInto:s=>new TextEncoder().encode(s)})}},
    http:{RequestMethod:{GET:'GET'},createHttp(){
      const request={on(name,fn){this[name]=fn},requestInStream(url){this.url=url;return new Promise(()=>{})},destroy(){}}
      requests.push(request)
      return request
    }},clearTimeout,setTimeout
  }
  const Channel=vm.runInNewContext(stripTypeScriptTypes(source)+'\nDeviceStreamChannel',sandbox)
  const stream=new Channel({origin:'https://server.test'},'thread',{hostId:'A',deviceId:'same',ios:sim},{
    video:(tag)=>pictures.push(tag),screen:()=>{},input:ready=>input.push(ready),stopped:(...args)=>failures.push(args)})
  return {stream,sockets,requests,messages,input,failures,pictures}
}

test('read-only pairing never opens input and denied access stops both transports',async()=>{
  for(const sim of [true,false]){
    const read=fakeChannel(sim,['orchestration:read'])
    await read.stream.start()
    await new Promise(resolve=>setImmediate(resolve))
    assert.equal(read.sockets.length,0)
    assert.equal(read.requests.length,sim?1:0)
    if(!sim) assert.equal(read.failures[0][1],true)
    read.stream.close()
    const denied=fakeChannel(sim,['orchestration:operate'])
    await denied.stream.start()
    assert.equal(denied.sockets.length+denied.requests.length,0)
    assert.equal(denied.failures[0][1],false)
  }
})
test('sim input requires admission, honors unavailability and stops on lease end',async()=>{
  const f=fakeChannel(true,['orchestration:read','orchestration:operate'])
  await f.stream.start()
  await new Promise(resolve=>setImmediate(resolve))
  const ws=f.sockets[0]
  const config=blocked=>ws.messageEvent(null,Uint8Array.of(0x82,...Buffer.from(JSON.stringify({
    width:360,height:800,orientation:'landscape_right',inputUnavailable:blocked}))).buffer)
  await f.stream.send('{}',3)
  config(true)
  ws.messageEvent(null,Uint8Array.of(0x83).buffer)
  await f.stream.send('{}',3)
  assert.equal(f.messages.length,0)
  config(false)
  await f.stream.send('{}',7)
  assert.deepEqual([...new Uint8Array(f.messages[0])],[7,123,125])
  ws.closeEvent(null,{code:4001})
  await f.stream.send('{}',3)
  assert.equal(f.failures[0][1],false)
  assert.equal(f.input.at(-1),false)
  assert.equal(f.messages.length,1)
})
test('stale Android socket cannot update a replacement feed or accept controls',async()=>{
  const f=fakeChannel(false,['orchestration:read','orchestration:operate'])
  await f.stream.start()
  await new Promise(resolve=>setImmediate(resolve))
  const ws=f.sockets[0]
  ws.messageEvent(null,new ArrayBuffer(9))
  assert.deepEqual(f.pictures,[0])
  ws.closeEvent(null,{code:1006})
  ws.messageEvent(null,new ArrayBuffer(9))
  await f.stream.send('{"type":"home"}')
  assert.deepEqual(f.pictures,[0])
  assert.equal(f.messages.length,0)
  assert.deepEqual(f.input,[true,false])
  assert.equal(f.failures[0][1],true)
})
