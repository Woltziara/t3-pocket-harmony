import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { audio } from '@kit.AudioKit'
import { speechRecognizer, textToSpeech } from '@kit.CoreSpeechKit'

export class Dictation {
  private engine?: speechRecognizer.SpeechRecognitionEngine
  private microphone?: audio.AudioCapturer
  private id: string = ''
  private finalText: string = ''
  private partial: string = ''
  private frame: Uint8Array = new Uint8Array(640)
  private used: number = 0
  private timer: number = -1
  private finishing: boolean = false
  private failure?: (message: string) => void

  async start(context: common.UIAbilityContext, update: (text: string) => void,
    complete: (text: string, error: string) => void): Promise<void> {
    const id = util.generateRandomUUID()
    this.id = id
    this.finalText = ''
    this.partial = ''
    this.used = 0
    this.finishing = false
    const fail = (error: string): void => {
      if (this.id !== id) return
      this.cancel()
      complete('',error)
    }
    this.failure = fail
    try {
      const access = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context,['ohos.permission.MICROPHONE'])
      if (this.id !== id) return
      if (access.authResults[0] !== 0) {
        fail('请在系统设置中允许 T3 Pocket 使用麦克风')
        return
      }
      const engine = await speechRecognizer.createEngine({language:'zh-CN',online:1})
      if (this.id !== id) { engine.shutdown(); return }
      this.engine = engine
      const microphone = await audio.createAudioCapturer({
        streamInfo:{
          samplingRate:audio.AudioSamplingRate.SAMPLE_RATE_16000,
          channels:audio.AudioChannel.CHANNEL_1,
          sampleFormat:audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType:audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        capturerInfo:{source:audio.SourceType.SOURCE_TYPE_MIC,capturerFlags:0}
      })
      if (this.id !== id) { await microphone.release(); return }
      this.microphone = microphone
      microphone.on('readData',(buffer: ArrayBuffer) => {
        if (this.id !== id || this.finishing) return
        try { this.write(new Uint8Array(buffer)) }
        catch (e) { fail('语音识别中断，请重新录入') }
      })
      engine.setListener({
        onStart: (sessionId: string) => {
          if (sessionId !== this.id || this.finishing) return
          microphone.start().then(() => {
            if (this.id !== id) return
            update('')
            clearTimeout(this.timer)
            this.timer = setTimeout(() => this.finish(),58000)
          }).catch(() => fail('麦克风启动失败'))
        },
        onEvent: () => {},
        onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (sessionId !== this.id) return
          this.partial = result.result
          if (result.isFinal) {
            this.finalText += this.partial
            this.partial = ''
          }
          update(this.finalText + this.partial)
        },
        onComplete: (sessionId: string) => {
          if (sessionId !== this.id) return
          const text = (this.finalText + this.partial).trim()
          this.release()
          complete(text,text ? '' : '没有识别到语音')
        },
        onError: (sessionId: string, code: number) => {
          if (sessionId === this.id) fail('语音识别失败（' + code + '）')
        }
      })
      this.timer = setTimeout(() => fail('语音识别启动超时'),12000)
      engine.startListening({sessionId:id,audioInfo:{audioType:'pcm',sampleRate:16000,soundChannel:1,sampleBit:16}})
    } catch (e) { fail('本机中文语音识别暂不可用，请检查系统语音服务') }
  }

  private write(bytes: Uint8Array): void {
    let offset = 0
    while (offset < bytes.length) {
      const size = Math.min(this.frame.length - this.used,bytes.length - offset)
      this.frame.set(bytes.subarray(offset,offset + size),this.used)
      offset += size
      this.used += size
      if (this.used === this.frame.length) {
        this.engine?.writeAudio(this.id,this.frame)
        this.used = 0
      }
    }
  }

  finish(): void {
    if (!this.id || this.finishing) return
    if (!this.engine) { this.failure?.('麦克风尚未就绪'); return }
    this.finishing = true
    clearTimeout(this.timer)
    try {
      if (this.used) {
        this.frame.fill(0,this.used)
        this.engine.writeAudio(this.id,this.frame)
      }
      this.timer = setTimeout(() => this.failure?.('语音识别超时，请重新录入'),10000)
      this.engine.finish(this.id)
    } catch (e) { this.failure?.('结束听写失败，请重新录入') }
  }

  cancel(): void {
    const id = this.id
    this.id = ''
    if (id) {
      try { this.engine?.cancel(id) } catch (e) {}
    }
    this.release()
  }

  private release(): void {
    this.failure = undefined
    this.id = ''
    clearTimeout(this.timer)
    const microphone = this.microphone
    this.microphone = undefined
    if (microphone) {
      try { microphone.off('readData') } catch (e) {}
      microphone.stop().catch(() => {}).then(() => microphone.release()).catch(() => {})
    }
    try { this.engine?.shutdown() } catch (e) {}
    this.engine = undefined
    this.frame.fill(0)
    this.finalText = ''
    this.partial = ''
  }
}

export class ReadAloud {
  private engine?: textToSpeech.TextToSpeechEngine
  private id: string = ''
  private remaining: string = ''

  async play(text: string, ended: (error: string) => void): Promise<void> {
    this.stop()
    const id = util.generateRandomUUID()
    this.id = id
    this.remaining = text.trim()
    const done = (error: string): void => {
      if (this.id !== id) return
      this.stop()
      ended(error)
    }
    try {
      const engine = await textToSpeech.createEngine({language:'zh-CN',person:13,online:1})
      if (this.id !== id) { engine.shutdown(); return }
      this.engine = engine
      const next = (): void => {
        if (id !== this.id) return
        if (!this.remaining) { done(''); return }
        let length = Math.min(3000,this.remaining.length)
        if (length < this.remaining.length) {
          const boundary = Math.max(this.remaining.lastIndexOf('。',length),this.remaining.lastIndexOf('\n',length))
          if (boundary > 1000) length = boundary + 1
          if (this.remaining.charCodeAt(length - 1) >= 0xD800 && this.remaining.charCodeAt(length - 1) <= 0xDBFF) length--
        }
        const chunk = this.remaining.slice(0,length)
        this.remaining = this.remaining.slice(length).trim()
        try { engine.speak(chunk,{requestId:util.generateRandomUUID()}) }
        catch (e) { done('朗读失败，请检查本机语音服务') }
      }
      engine.setListener({
        onStart: () => {},
        onComplete: (requestId: string,response: textToSpeech.CompleteResponse) => {
          if (response.type === 1) next()
        },
        onStop: () => done(''),
        onError: () => done('朗读失败，请检查本机语音服务')
      })
      next()
    } catch (e) { done('本机朗读暂不可用') }
  }

  stop(): void {
    this.id = ''
    this.remaining = ''
    const engine = this.engine
    this.engine = undefined
    try { engine?.stop() } catch (e) {}
    try { engine?.shutdown() } catch (e) {}
  }
}
