import test from 'node:test'
import assert from 'node:assert/strict'
import { LocalWebSocks } from '../entry/src/main/ets/pages/LocalWebSocks.ts'

const greeting=[5,1,0]
const host=[...Buffer.from('localhost')]
const cases=[
  [4,1,20,57,127,0,0,1,0],
  [4,1,20,57,0,0,0,1,65,0,...host,0],
  [...greeting,5,1,0,1,127,0,0,1,20,57],
  [...greeting,5,1,0,3,host.length,...host,20,57],
  [...greeting,5,1,0,4,...Array(15).fill(0),1,20,57]
]

test('SOCKS4/4a/5 CONNECT tolerates fragmentation and preserves coalesced TLS bytes',()=>{
  for(const head of cases) {
    for(let split=0;split<head.length;split++) {
      const decoder=new LocalWebSocks()
      const hello=[]
      const respond=data=>hello.push(...new Uint8Array(data))
      const tls=[22,3,1,0,255,128,0]
      for(const byte of head.slice(0,split)) assert.equal(decoder.feed(Uint8Array.of(byte).buffer,respond),undefined)
      const result=decoder.feed(new Uint8Array([...head.slice(split),...tls]).buffer,respond)
      assert.equal(result.port,5177)
      assert.deepEqual([...new Uint8Array(result.payload)],tls)
      assert.deepEqual(hello,head[0]===5?[5,0]:[])
      assert.deepEqual([...new Uint8Array(result.reply)],head[0]===5?[5,0,0,1,0,0,0,0,0,0]:[0,90,0,0,0,0,0,0])
    }
  }
})

test('reject non-loopback, DNS confusion, UDP, port zero, repeated greetings and unsupported auth',()=>{
  for(const packet of [
    [4,1,1,1,169,254,169,254,0],
    [4,1,1,1,0,0,0,1,0,...Buffer.from('localhost.example'),0],
    [5,1,2],
    [...greeting,5,3,0,1,127,0,0,1,20,57],
    [...greeting,5,1,0,1,127,0,0,2,20,57],
    [...greeting,5,1,0,3,10,...host,0,20,57],
    [...greeting,5,1,0,3,host.length,...host,0,0],
    [...greeting,5,1,0,4,...Array(16).fill(0),20,57],
    [...greeting,4,1,20,57,127,0,0,1,0],
    [4,1,1,1,127,0,0,1,...Array(256).fill(1)]
  ]) assert.throws(()=>new LocalWebSocks().feed(new Uint8Array(packet).buffer,()=>{}))
})

import { execFileSync } from 'node:child_process'
import { mkdtempSync, rmSync, readFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import net from 'node:net'
import tls from 'node:tls'
import { once } from 'node:events'

test('loopback CONNECT carries a real TLS session, including certificate checks and subresource bytes',async t=>{
  const tmp=mkdtempSync(join(tmpdir(),'studio-tls-'))
  const key=join(tmp,'key.pem'),cert=join(tmp,'cert.pem')
  t.after(()=>rmSync(tmp,{recursive:true,force:true}))
  execFileSync('openssl',['req','-nodes','-x509','-newkey','rsa:2048','-days','1','-subj','/CN=localhost',
    '-keyout',key,'-out',cert],{stdio:'ignore'})
  const listen=async server=>{
    server.listen(0,'127.0.0.1')
    await once(server,'listening')
    t.after(()=>server.close())
    return server.address().port
  }
  const api=tls.createServer({key:readFileSync(key),cert:readFileSync(cert)},socket=>{
    socket.once('data',request=>{
      assert.equal(request.toString(),'GET /app.js HTTP/1.1\r\nHost: localhost\r\n\r\n')
      socket.end('HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: text/javascript\r\n\r\ndocument.title="ok"')
    })
  })
  const port=await listen(api)
  const proxy=await listen(net.createServer(socket=>{
    const decoder=new LocalWebSocks()
    const route=bytes=>{
      const chunk=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.length)
      const result=decoder.feed(chunk,b=>socket.write(Buffer.from(b)))
      if(!result)return
      assert.equal(result.port,port)
      socket.off('data',route)
      const service=net.connect(port,'127.0.0.1',()=>{
        socket.write(Buffer.from(result.reply))
        service.write(Buffer.from(result.payload))
        socket.pipe(service).pipe(socket)
      })
      socket.on('close',()=>service.destroy())
      service.on('error',()=>socket.destroy())
    }
    socket.on('error',()=>socket.destroy())
    socket.on('data',route)
  }))
  const client=async trusted=>{
    const socket=net.connect(proxy,'127.0.0.1')
    try{
      await once(socket,'connect')
      socket.write(Buffer.from([5,1,0]))
      assert.deepEqual([...(await once(socket,'data'))[0]],[5,0])
      socket.write(Buffer.from([5,1,0,3,host.length,...host,port>>8,port&255]))
      assert.equal((await once(socket,'data'))[0][1],0)
      const stream=tls.connect({socket,servername:'localhost',ca:trusted?readFileSync(cert):[],rejectUnauthorized:true})
      await once(stream,'secureConnect')
      assert.equal(stream.authorized,true)
      stream.write('GET /app.js HTTP/1.1\r\nHost: localhost\r\n\r\n')
      const body=(await once(stream,'data'))[0].toString()
      assert.match(body,/document.title="ok"/)
    }finally{socket.destroy()}
  }
  await assert.rejects(client(false),{code:'DEPTH_ZERO_SELF_SIGNED_CERT'})
  await client(true)
})
