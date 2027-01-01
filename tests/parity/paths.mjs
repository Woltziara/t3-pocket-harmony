import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
export function file(p){
  const [source,...parts]=p.split('/')
  if(!['android','candidate'].includes(source)) throw Error('Unknown source')
  return pathToFileURL(join(process.argv[source==='android'?2:3], ...parts))
}
