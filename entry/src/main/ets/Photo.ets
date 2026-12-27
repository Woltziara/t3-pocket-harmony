import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { PhotoInfo } from './Wire'

export interface Photo { info: PhotoInfo; bytes: ArrayBuffer; uri: string }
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
