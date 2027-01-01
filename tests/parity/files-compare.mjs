import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {isDeepStrictEqual} from 'node:util'
import {stripTypeScriptTypes} from 'node:module'
try {
  const [android,app='.']=process.argv.slice(2)
  const feature=join(android,'apps/mobile/src/features/files')
  const ets=join(app,'entry/src/main/ets')
  const read=(dir,file)=>readFileSync(join(dir,file),'utf8')
  const screen=read(feature,'ThreadFilesRouteScreen.tsx')
  const original=read(feature,'useFullFileText.ts')
  const page=read(ets,'pages/Workspace.ets')
  const client=read(ets,'Studio.ets')
  const source=read(ets,'FilePreview.ts')
  const extract=(s,re)=>{
    const hits=[...s.matchAll(re)]
    if(hits.length!==1)throw Error('review anchor '+re)
    return hits[0][1]
  }
  const bytes=extract(original,/const MOBILE_FULL_FILE_MAX_BYTES = ([0-9 *]+);/g)
  const limit=bytes.split('*').reduce((total,item)=>total*Number(item),1)
  const helpers=stripTypeScriptTypes(source.slice(source.indexOf('export const FULL_THREAD_FILE_BYTES')).replaceAll('export ',''))
  const {validFullTextLength,sourcePages}=Function(helpers+';return {validFullTextLength,sourcePages}')()
  const tests=[]
  function check(name,a,h){tests.push([name,a,h]); if(!isDeepStrictEqual(a,h))console.log('DIFF',name,a,h)}
  check('truncated condition',screen.includes('fileData?.truncated === true && fileData.byteLength <= MOBILE_FULL_FILE_MAX_BYTES'),
    /result\.truncated[\s\S]{0,100}result.byteLength<=FULL_THREAD_FILE_BYTES/.test(page))
  const disposition=extract(original,/disposition: "(\w+)"/g)
  check('resource',original.includes('_tag: "media-file"')&&disposition==='attachment',
    /_tag:'media-file',[^\n]+disposition:'attachment'/.test(client)&&page.includes('await fullThreadText('))
  check('length check',original.includes('response.headers["content-length"]')&&original.includes('length <= MOBILE_FULL_FILE_MAX_BYTES'),
    client.includes("headers['content-length']")&&client.includes('maxLimit:FULL_THREAD_FILE_BYTES')&&client.includes('validFullTextLength('))
  for(const length of [0,1,160000,limit-1,limit,limit+1]){
    check('bytes '+length,length<=limit,validFullTextLength(String(length),length))
  }
  for(const value of ['','-1','NaN','0x10','12.1','9'])check('invalid or stale '+value,false,validFullTextLength(value,16))
  for(const sample of ['','abc','x'.repeat(159999)+'🎨中','a\n'.repeat(240002),'x'.repeat(480001)]){
    const starts=sourcePages(sample)
    const chunks=starts.map((start,index)=>sample.slice(start,starts[index+1]))
    check('paged source '+sample.length,true,chunks.join('')===sample &&
      chunks.every(chunk=>chunk.length<=160000&&!/[\uD800-\uDBFF]$/.test(chunk)))
  }
  check('raw view can reach subsequent pages',true,page.includes('this.sourceWindow(this.file.contents)') && page.includes('this.sourcePage++'))
  const differences=tests.filter(([,a,b])=>!isDeepStrictEqual(a,b)).length
  console.log('Thread file checks',tests.length,'differences',differences)
  process.exitCode=differences?1:0
}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
