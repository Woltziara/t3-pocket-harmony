import test from 'node:test'
import assert from 'node:assert/strict'
import {attachmentImageSize, attachmentPreviewKind} from '../entry/src/main/ets/pages/AuxiliaryPreview.ts'

const file = { type:'file', id:'a', name:'result.json', mimeType:'application/json', sizeBytes:32 }

test('preview handles text in the viewer and excludes oversized, missing and opaque attachments', () => {
  assert.equal(attachmentPreviewKind(file),'text')
  assert.equal(attachmentPreviewKind({...file,mimeType:'text/html; charset=UTF-8'}),'text')
  assert.equal(attachmentPreviewKind({...file,mimeType:'application/octet-stream'}),'text')
  assert.equal(attachmentPreviewKind({...file,mimeType:'application/pdf'}),'pdf')
  assert.equal(attachmentPreviewKind({...file,id:''}),'')
  for (const sizeBytes of [1.2,NaN,0,-10,512*1024+1]) {
    assert.equal(attachmentPreviewKind({...file,sizeBytes}),'')
  }
})

test('preview bounds both compressed payloads and decoded dimensions', () => {
  const image = {...file,mimeType:'image/jpeg',sizeBytes:8*1024*1024}
  assert.equal(attachmentPreviewKind(image),'image')
  assert.equal(attachmentPreviewKind({...image,sizeBytes:image.sizeBytes+1}),'')
  assert.equal(attachmentPreviewKind({...image,mimeType:'image/svg+xml'}),'')
  assert.equal(attachmentImageSize(1024,720),1)
  assert.equal(attachmentImageSize(4096,2160),0.5)
  assert.equal(attachmentImageSize(2160,4096),0.5)
  assert.throws(()=>attachmentImageSize(8000,8000))
  assert.throws(()=>attachmentImageSize(0,1))
})

import {voiceDuration, mediaDuration, attachmentPages, readRecording} from '../entry/src/main/ets/pages/AuxiliaryPreview.ts'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import {resolve} from 'node:path'

test('gallery is confined to the selected message, deduplicates ids and never silently changes the chosen file',()=>{
  const picture={...file,id:'first',mimeType:'image/png'}
  const next={...picture,id:'second'}
  assert.deepEqual(attachmentPages(next,[picture,file,next,{...next,name:'wrong'},null]),[picture,next])
  assert.deepEqual(attachmentPages(picture,[next]),[picture])
  assert.deepEqual(attachmentPages(file,[picture,next]),[file])
  assert.deepEqual(attachmentPages(picture,[null,{...next,sizeBytes:9*1024*1024},picture]),[picture])
})

test('audio and document classification respects the in-memory transport bound and declared type',()=>{
  for(const [mimeType,kind] of [['audio/mp4','audio'],['audio/wav','audio'],['audio/mpeg','audio'],
    ['application/pdf','pdf'],['application/epub+zip','epub']]) {
    const media={...file,name:'fixture',mimeType,sizeBytes:20*1024*1024}
    assert.equal(attachmentPreviewKind(media),kind)
    assert.equal(attachmentPreviewKind({...media,sizeBytes:media.sizeBytes+1}),'')
  }
  assert.equal(mediaDuration(3605000),'60:05')
  assert.equal(mediaDuration(-1),'0:00')
  assert.equal(mediaDuration(NaN),'0:00')
})

test('recording source supports non-sequential AVPlayer reads without returning trailing or out-of-bounds data',()=>{
  const data=new Uint8Array([1,2,3,4])
  const output=new ArrayBuffer(3)
  assert.equal(readRecording(data,output,100,2),2)
  assert.deepEqual([...new Uint8Array(output)],[3,4,0])
  assert.equal(readRecording(data,output,3,0),3)
  assert.deepEqual([...new Uint8Array(output)],[1,2,3])
  assert.equal(readRecording(data,output,10,4),-1)
  for (const offset of [-1,1.5,NaN,undefined]) assert.equal(readRecording(data,output,3,offset),-2)
  assert.equal(readRecording(data,output,-1,0),-2)
  assert.deepEqual([...data],[1,2,3,4])
})

if (process.env.TASK_ANDROID_SOURCE) {
  const source=readFileSync(resolve(process.env.TASK_ANDROID_SOURCE,'packages/shared/src/speech.ts'),'utf8')
  const code=source.slice(source.indexOf('export function voiceMessageDuration'),source.indexOf('/** 16 kHz mono PCM'))
  const duration=Function(stripTypeScriptTypes(code.replace('export ',''))+'\nreturn voiceMessageDuration')()
  test('frozen Android voice metadata comparison includes typed, missing MIME, malformed and truncated records',()=>{
    for(const name of ['Voice.wav','Voice 10.wav','Voice 0.wav','recording-1234567890123.wav',
      'recording-1234567890123-1080ms.m4a','recording-1234567890123-001ms.m4a','clip.m4a','image.jpeg']){
      for(const sizeBytes of [0,44,47,32044]) {
        for(const mimeType of ['','audio/mp4','audio/wav','application/json']) {
          const info={name,mimeType,sizeBytes}
          assert.equal(voiceDuration(info)??null,duration(info),name)
        }
      }
    }
  })
}
