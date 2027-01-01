import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { picker, fileUri } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'
import { PhotoInfo } from './Wire'

export interface Photo { info: PhotoInfo; bytes: ArrayBuffer; uri: string }
export async function saveDocument(context: common.UIAbilityContext,name: string,data: ArrayBuffer): Promise<boolean> {
  const safe = name.replace(/[\u0000-\u001f\\/]/g,'_').trim().slice(0,200)
  const locations = await new picker.DocumentViewPicker(context).save({newFileNames:[safe || 'attachment']})
  if (!locations.length) return false
  const file = await fs.open(locations[0],fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
  try {
    if (await fs.write(file.fd,data) !== data.byteLength) throw new Error('仅写入部分附件')
    return true
  } finally { await fs.close(file) }
}
export async function chooseDocument(context: common.UIAbilityContext,maxBytes: number): Promise<Photo | undefined> {
  const documents = await new picker.DocumentViewPicker(context).select({maxSelectNumber:1})
  if (!documents.length) return undefined
  const uri = documents[0]
  const file = await fs.open(uri,fs.OpenMode.READ_ONLY)
  try {
    const bytes = (await fs.stat(file.fd)).size
    if (!bytes || bytes > maxBytes) throw new Error('文件为空或超过 Studio 的附件大小限制')
    const data = new ArrayBuffer(bytes)
    if (await fs.read(file.fd,data) !== bytes) throw new Error('无法完整读取文件')
    const name = new fileUri.FileUri(uri).name.replace(/[\u0000-\u001f\\/]/g,'_').trim().slice(0,200)
    const info: PhotoInfo = {type:'file',name:name || 'attachment',mimeType:'application/octet-stream',sizeBytes:bytes}
    return {info:info,bytes:data,uri:uri}
  } finally { await fs.close(file) }
}
export async function choose(): Promise<Photo | undefined> {
  const picker = new photoAccessHelper.PhotoViewPicker()
  try {
    const result = await picker.select({MIMEType:photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber:1})
    if (!result.photoUris.length) return undefined
    const uri = result.photoUris[0]
    const file = await fs.open(uri,fs.OpenMode.READ_ONLY)
    try {
      const n = (await fs.stat(file.fd)).size
      if (n < 12 || n > 10485760) throw new Error('请选择 10 MB 以内的图片')
      const data = new ArrayBuffer(n)
      if (await fs.read(file.fd,data) !== n) throw new Error('图片尚未下载完成')
      const b = new Uint8Array(data)
      let kind = ''
      if (b[0] === 255 && b[1] === 216 && b[2] === 255) kind = 'jpeg'
      if (b[0] === 137 && b[1] === 80 && b[2] === 78 && b[3] === 71) kind = 'png'
      if (b[0] === 82 && b[1] === 73 && b[8] === 87 && b[9] === 69 && b[10] === 66 && b[11] === 80) kind = 'webp'
      if (!kind) throw new Error('请选用 PNG、JPEG 或 WebP 图片')
      const info: PhotoInfo = {type:'image',name:'mobile.'+kind,mimeType:'image/'+kind,sizeBytes:n}
      return {info:info,bytes:data,uri:uri}
    } finally {
      try { await fs.close(file) } catch (e) { throw new Error('文件关闭失败') }
    }
  } catch (e) {
    const message = (e as Error).message || ''
    if (message.startsWith('请')) throw new Error(message)
    throw new Error('无法读取图片')
  }
}

function queuedPath(context: common.UIAbilityContext, id: string): string {
  if (!/^[0-9a-f-]{36}$/i.test(id)) throw new Error('附件编号无效')
  return context.filesDir + '/offline-' + id
}

export async function storeQueuedAttachment(context: common.UIAbilityContext,id: string,data: ArrayBuffer): Promise<void> {
  const file = await fs.open(queuedPath(context,id),fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
  try {
    if (await fs.write(file.fd,data) !== data.byteLength) throw new Error('离线附件保存失败')
  } finally { await fs.close(file) }
}

export async function readQueuedAttachment(context: common.UIAbilityContext,id: string,size: number): Promise<ArrayBuffer> {
  const file = await fs.open(queuedPath(context,id),fs.OpenMode.READ_ONLY)
  try {
    if ((await fs.stat(file.fd)).size !== size) throw new Error('离线附件大小已改变')
    const data = new ArrayBuffer(size)
    if (await fs.read(file.fd,data) !== size) throw new Error('离线附件读取失败')
    return data
  } finally { await fs.close(file) }
}

export function removeQueuedAttachment(context: common.UIAbilityContext,id: string): void {
  try { fs.unlinkSync(queuedPath(context,id)) } catch (e) {}
}
