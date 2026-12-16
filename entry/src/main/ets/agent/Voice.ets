import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { speechRecognizer } from '@kit.CoreSpeechKit'
import { command } from './Policy'

// CoreSpeechKit owns the microphone in recognitionMode 0 and streams partial results.
export class Voice {
  private epoch: number = 0
  private engine?: speechRecognizer.SpeechRecognitionEngine
  private timer: number = -1
  private session: string = ''
  close(): void {
    ++this.epoch
    clearTimeout(this.timer)
    const engine = this.engine
    this.engine = undefined
    if (!engine) return
    try { if (engine.isBusy()) engine.cancel(this.session) } catch (_) {}
    try { engine.shutdown() } catch (_) {}
  }
  async listen(context: common.UIAbilityContext, report: (value: string, cmd: number) => void): Promise<void> {
    this.close()
    const epoch = this.epoch
    const finish = (reason: string): void => {
      if (epoch !== this.epoch) return
      this.close()
      report(reason, -3)
    }
    try {
      const auth = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.MICROPHONE'])
      if (epoch !== this.epoch) return
      if (auth.authResults[0] !== 0) { finish('未授权麦克风，可使用按钮'); return }
      const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1,
        extraParams: { 'recognizerMode': 'long' } })
      if (epoch !== this.epoch) { engine.shutdown(); return }
      this.engine = engine
      this.session = 'sky_' + Date.now()
      let last = -1
      const listener: speechRecognizer.RecognitionListener = {
        onStart: (id: string, msg: string) => {
          if (epoch === this.epoch) report('请说「雪山」「开始」或「停止」', -1)
        },
        onEvent: (id: string, code: number, msg: string) => {
          if (code === 1) last = -1
        },
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (epoch !== this.epoch) return
          const cmd = command(result.result)
          report(result.result, cmd === last ? -1 : cmd)
          if (cmd !== -1) last = cmd
        },
        onComplete: (id: string, msg: string) => finish('语音会话结束'),
        onError: (id: string, code: number, msg: string) => finish('离线语音不可用 · ' + code)
      }
      engine.setListener(listener)
      this.timer = setTimeout(() => finish('语音会话结束'), 60000)
      engine.startListening({ sessionId: this.session,
        audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
        extraParams: { 'recognitionMode': 0 } })
    } catch (_) { finish('无法启动离线语音，请检查语音包和授权') }
  }
}

