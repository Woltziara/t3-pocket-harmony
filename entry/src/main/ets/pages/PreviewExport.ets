import { http } from '@kit.NetworkKit'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { Session } from '../Wire'
import { previewTicket } from '../Studio'
import { pairedViewerOrigin, PreviewDownload, previewDownloadPath } from './PreviewProtocol'

// The wire event supplies metadata, never a fetch location. A fresh media ticket
// belongs to the current Studio only, not to the site rendered inside its tab.
export class PreviewExport {
  private connection?:http.HttpRequest=undefined
  private canceled:boolean=false
  private interrupt?:()=>void=undefined

  cancel():void {
    this.canceled=true
    this.interrupt?.()
    this.connection?.destroy()
    this.connection=undefined
  }

  private async receive(url:string,file:fs.File,expected:number):Promise<void> {
    const reader=http.createHttp()
    this.connection=reader
    try {
      await new Promise<void>((resolve,reject) => {
        let ended=false
        let accepted=false
        let done=false
        let bytes=0
        const fail=():void => {
          if (done) return
          done=true
          reject(new Error('下载已中断，请重新下载'))
        }
        const verify=():void => {
          if (done || !ended || !accepted) return
          if (bytes!==expected) { fail();return }
          done=true
          resolve()
        }
        this.interrupt=fail
        reader.on('dataReceive',(data:ArrayBuffer) => {
          if (done) return
          bytes+=data.byteLength
          if (this.canceled || bytes>expected) { fail();return }
          try {
            if (fs.writeSync(file.fd,data)!==data.byteLength) fail()
          } catch (_) { fail() }
        })
        reader.on('dataEnd',() => { ended=true; verify() })
        reader.requestInStream(url,{method:http.RequestMethod.GET,maxRedirects:0,usingCache:false,
          connectTimeout:8000,readTimeout:30000}).then((status:number) => {
          if (status!==200) { fail();return }
          accepted=true
          verify()
        }).catch(() => fail())
      })
    } finally {
      this.interrupt=undefined
      if (this.connection===reader) { this.connection=undefined; reader.destroy() }
    }
  }

  async save(context:common.UIAbilityContext,session:Session,thread:string,tab:string,item:PreviewDownload):Promise<boolean> {
    if (!pairedViewerOrigin(session.origin)) throw new Error('连接已失效')
    const path=previewDownloadPath(thread,tab,item.id)
    const target=context.cacheDir+'/preview-'+util.generateRandomUUID()
    const ticket=await previewTicket(session)
    if (this.canceled) return false
    const temp=await fs.open(target,fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC)
    try {
      await this.receive(session.origin+path+'&wsTicket='+encodeURIComponent(ticket),temp,item.sizeBytes)
      if (this.canceled) return false
      const places=await new picker.DocumentViewPicker(context).save({newFileNames:[item.fileName]})
      if (this.canceled || !places.length) return false
      const out=await fs.open(places[0],fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
      try {
        if (this.canceled) return false
        await fs.copyFile(target,out.fd)
        if ((await fs.stat(out.fd)).size!==item.sizeBytes) throw new Error('写入不完整')
      } finally { await fs.close(out) }
      return true
    } finally {
      try { await fs.close(temp) } finally { await fs.unlink(target).catch(()=>{}) }
    }
  }
}
