import { DrawProbe } from '../agent/DrawProbe'
import { Painted, visualRoute } from '../agent/Ocr'
import { common } from '@kit.AbilityKit'
import native from 'libskytouch.so'
import { LocalAgent } from '../agent/LocalAgent'
import { Voice } from '../agent/Voice'
import { ChangeSignal } from '../agent/Policy'
import { SYSTEM_BUILD, armTask, selectPhoneTask, readPhoneStatus, cancelPhoneTask } from '../agent/SystemMode'

const INK: string = '#143E35'
const MUTED: string = '#62766E'
const LIME: string = '#C4F589'
const PATHS: string[] = ['晨曦山谷', '白鹭湖畔', '赤岩峡谷', '海湾栈道', '碧潭小径', '风车山脊',
  '松林步道', '橘色荒原', '青石溪谷', '云间草甸', '日落崖顶', '雪山环线']
const DISTANCES: string[] = ['2.1', '3.4', '5.8', '2.7', '4.1', '8.2', '3.6', '6.1', '4.9', '5.6', '3.9', '7.2']
const SCENES: Resource[] = [$r('app.media.land0'), $r('app.media.land1'), $r('app.media.land2'), $r('app.media.land3')]
const GOALS: number[] = [3, 6, 11]
const TASKS: string[] = ['蓝牙', '显示和亮度', '声音和振动']

// Stable IDs are also indices only because this demo catalog is immutable.
class RouteSource implements IDataSource {
  totalCount(): number { return PATHS.length }
  getData(index: number): number { return index }
  registerDataChangeListener(listener: DataChangeListener): void {}
  unregisterDataChangeListener(listener: DataChangeListener): void {}
}

@Entry
@Component
struct Index {
  @State targetBundle: string = ''
  @State targetText: string = ''
  @State viaText: string = ''
  @State proofText: string = ''
  @State phone: boolean = false
  @State goal: number = 2
  @State active: boolean = false
  @State saved: number[] = []
  @State message: string = '从列表中找到路线并收藏'
  @State details: string = 'FrameNode  ·  本地 1-NN 模型'
  @State phase: number = -1
  @State listening: boolean = false
  @State heard: string = ''
  @State recording: boolean = false
  @State budget: string = ''
  @State stream: string = '屏幕流'
  @State phoneStatus: string = SYSTEM_BUILD ? '请先在系统中启用 SkyDive 辅助功能' : '当前安装包未包含系统扩展'
  private scroller: Scroller = new Scroller()
  private routes: RouteSource = new RouteSource()
  private voice: Voice = new Voice()
  private agent?: LocalAgent
  private version: number = 0
  private visualChanges?: ChangeSignal
  private scrolling: boolean = false
  private firstVisible: number = -1
  private lastVisible: number = -1
  private captureVersion: number = 0
  private changed(index: number = -1): void {
    if (!this.active || (index >= 0 && index !== GOALS[this.goal])) return
    this.agent?.changes.notify()
    this.visualChanges?.notify()
  }
  private frames: number = 0
  private epoch: number = 0
  private consentPending: boolean = false

  private probe?: DrawProbe
  @State probeStep: number = 0
  @State probePrefix: string = ''

  private handleProbe(action: string): boolean {
    if (!this.active || !this.probe) return false
    if (action === 'route' && this.probeStep === 1) {
      this.probeStep = 2
      return this.probeStep === 2
    }
    const id = GOALS[this.goal]
    if (action !== 'save' || this.probeStep !== 2 || this.saved.includes(id)) return false
    this.save(id)
    this.probeStep = 3
    return this.saved.includes(id)
  }

  private quickRun(): void {
    this.cancel()
    const run = this.version
    const id = GOALS[this.goal]
    if (this.saved.includes(id)) {
      this.message = '该路线已收藏，请先重置列表'
      return
    }
    this.active = true
    this.message = '打开路线 → 收藏 → 验证'
    this.details = '监听新节点与绘制时序'
    this.probePrefix = 'quick-' + run + '-' + id + '-'
    this.probe = new DrawProbe(this.getUIContext(), this.probePrefix,
      (action: string): boolean => run === this.version && this.handleProbe(action),
      (ok: boolean, result: string) => {
        if (run !== this.version) return
        this.phase = ok ? 3 : -1
        this.message = ok ? '已验证 · ' + PATHS[id] : '未通过验证'
        this.details = result
        this.active = false
        this.probeStep = 0
        this.probe = undefined
      })
    this.probe.start()
    this.probeStep = 1
  }

  private cancel(): void {
    this.probe?.stop()
    this.probe = undefined
    this.probeStep = 0
    ++this.version
    this.agent?.stop()
    this.agent = undefined
    this.visualChanges?.close()
    this.visualChanges = undefined
    if (this.active) {
      this.active = false
      this.message = '操作已停止'
      this.phase = -1
    }
  }

  private save(index: number): void {
    if (!this.saved.includes(index)) this.saved = this.saved.concat([index])
  }

  private async start(choice: number, visionOnly: boolean = false): Promise<void> {
    this.cancel()
    this.goal = choice
    const id = GOALS[choice]
    const run = this.version
    this.active = true
    this.phase = 0
    this.message = '感知 · ' + PATHS[id]
    this.details = '读取路线列表与按钮位置'
    const reset = !visionOnly && this.saved.includes(id)
    if (reset) {
      this.saved = this.saved.filter((value: number) => value !== id)
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
    }
    const visual = async (): Promise<string> => {
      this.message = '等待画面 · 本机文字识别'
      this.details = '确认路线和同一行的收藏按钮'
      const changes = new ChangeSignal()
      this.visualChanges = changes
      return visualRoute(this.getUIContext(), PATHS[id], () => run === this.version && this.active && !this.phone, changes)
    }
    const controller = new LocalAgent(this.getUIContext(), this.scroller, {
      visual: visual,
      beforeTouch: (): Promise<boolean> => {
        const painted = new ChangeSignal()
        this.getUIContext().postFrameCallback(new Painted(painted))
        return painted.after(0, Date.now() + 1500)
      },
      update: (phase: number, msg: string, count: number) => {
        this.phase = phase
        this.message = msg
        this.details = '感知 ' + count + ' 个子节点 · 目标 ' + PATHS[id]
      },
      scrolling: (): boolean => this.scrolling,
      inViewport: (index: number): boolean => index >= this.firstVisible && index <= this.lastVisible,
      fallbackTap: (index: number) => this.save(index)
    })
    this.agent = controller
    try {
      const result = visionOnly ? await visual() : await controller.run(id, reset)
      if (run !== this.version) return
      this.phase = 3
      this.message = '已验证 · ' + PATHS[id] + '已收藏'
      this.details = result
    } catch (err) {
      if (run !== this.version) return
      this.message = '未通过验证'
      this.details = (err as Error).message
      this.phase = -1
    } finally {
      if (run === this.version) {
        this.active = false
        this.visualChanges?.close()
        this.visualChanges = undefined
        this.agent = undefined
      }
    }
  }

  private toggleVoice(): void {
    if (this.listening) {
      this.voice.close()
      this.listening = false
      this.heard = ''
      return
    }
    this.listening = true
    this.heard = '正在准备离线识别…'
    this.voice.listen(this.getUIContext().getHostContext() as common.UIAbilityContext,
      (value: string, cmd: number) => {
        this.heard = this.phone && value.includes('请说') ? '请说「显示和亮度」「声音和振动」或「蓝牙」' : value
        if (cmd === -3) this.listening = false
        if (cmd === -2) {
          this.cancel()
          if (this.phone && SYSTEM_BUILD) {
            cancelPhoneTask((this.getUIContext().getHostContext() as common.UIAbilityContext).filesDir)
            this.phoneStatus = '已取消待执行的导航'
          }
        }
        if (this.phone && SYSTEM_BUILD && this.listening && cmd !== -2) {
          const label = TASKS.find((name: string) => value.includes(name))
          if (label && !/不要|取消|停止/.test(value)) {
            this.voice.close()
            this.listening = false
            this.navigate(label)
          }
        }
        if (cmd >= 0 && !this.phone && (!this.active || (cmd < 3 && cmd !== this.goal))) {
          this.start(cmd === 3 ? this.goal : cmd)
        }
      })
  }

  private stopVideo(label: string = '屏幕流'): void {
    ++this.captureVersion
    if (this.recording) native.stopVideo()
    this.recording = false
    this.stream = label
    this.consentPending = false
  }

  private toggleVideo(): void {
    if (this.recording) { this.stopVideo(); return }
    const version = ++this.captureVersion
    this.epoch = Date.now()
    this.frames = 0
    const code = native.startVideo((state: number[]) => {
      if (version !== this.captureVersion) return
      this.consentPending = false
      if (state[0] !== 0) { this.stopVideo('已停 · ' + state[0]); return }
      const now = Date.now()
      if (now - this.epoch >= 500) {
        this.stream = Math.round((state[1] - this.frames) * 1000 / (now - this.epoch)) + ' FPS · 停止'
        this.frames = state[1]
        this.budget = '本机采样 ' + state[1] + ' 帧 · 候选 ' + state[3] + ' 帧 · 上传 0 帧'
        this.epoch = now
      } else if (this.frames === 0) this.stream = '采集中 · 停止'
    })
    if (code !== 0) { ++this.captureVersion; this.stream = '重试 · ' + code; return }
    this.recording = true
    this.budget = ''
    this.consentPending = true
    this.stream = '等待授权'
  }

  private async navigate(label: string): Promise<void> {
    if (!SYSTEM_BUILD) return
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      this.phoneStatus = selectPhoneTask(ctx.filesDir, label)
      await ctx.startAbility({ bundleName: 'com.huawei.hmos.settings',
        abilityName: 'com.huawei.hmos.settings.MainAbility' })
    } catch (_) {
      cancelPhoneTask(ctx.filesDir)
      this.phoneStatus = '未能启动系统设置'
    }
  }

  onPageShow(): void {
    if (SYSTEM_BUILD && this.phone) {
      const dir = (this.getUIContext().getHostContext() as common.UIAbilityContext).filesDir
      cancelPhoneTask(dir)
      this.phoneStatus = readPhoneStatus(dir) || '已返回，未完成的操作已取消'
    }
  }

  onPageHide(): void {
    this.cancel()
    this.voice.close()
    this.listening = false
    this.heard = ''
    if (!this.phone && !this.consentPending) this.stopVideo()
  }

  aboutToDisappear(): void {
    this.onPageHide()
    this.stopVideo()
  }

  private reset(): void {
    this.cancel()
    this.saved = []
    this.phase = -1
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
    this.message = '从列表中找到路线并收藏'
    this.details = 'FrameNode  ·  本地 1-NN 模型'
  }

  @Builder
  private route(index: number) {
    Row({ space: 12 }) {
      Image(SCENES[index === 11 ? 1 : (index === 6 ? 3 : index % 4)])
        .width(66).height(52).objectFit(ImageFit.Cover).borderRadius(12)
      Column({ space: 5 }) {
        Text(PATHS[index]).fontSize(16).fontWeight(FontWeight.Medium).fontColor(INK)
        Text(DISTANCES[index] + ' km   ·   ' + (Number(DISTANCES[index]) > 5 ? '进阶' : '轻松'))
          .fontSize(12).fontColor(MUTED)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button({ type: ButtonType.Capsule }) {
        if (this.saved.includes(index)) {
          Text('已收藏').id('saved-' + index).fontColor('#24572F').fontSize(13)
            .onAppear(() => this.changed(index)).onDisAppear(() => this.changed(index))
            .onAreaChange(() => this.changed(index))
        } else {
          Text('＋ 收藏').fontColor(INK).fontSize(13)
        }
      }
      .id('bookmark-' + index).width(76).height(38).padding(0)
      .onAppear(() => this.changed(index)).onAreaChange(() => this.changed(index))
      .backgroundColor(this.saved.includes(index) ? LIME : '#EFF4EE')
      .onClick(() => {
        if (this.saved.includes(index)) {
          if (!this.active) {
            this.saved = this.saved.filter((v: number) => v !== index)
            this.phase = -1
            this.message = '已取消收藏'
            this.details = '可重新运行任务'
          }
        } else this.save(index)
      })
    }.width('100%').height(76).padding({ left: 12, right: 12 })
    .backgroundColor(this.active && index === GOALS[this.goal] ? '#F2FBE6' : '#FFFFFF')
  }

  @Builder
  private demo() {
    Column({ space: 13 }) {
      Row() {
        Text('收藏一条路线').fontSize(21).fontWeight(FontWeight.Bold).fontColor(Color.White)
        Blank()
        Text('本地模型').fontSize(12).fontColor(LIME)
      }.width('100%')
      Row({ space: 6 }) {
        ForEach(GOALS, (id: number, pos: number) => {
          Button(PATHS[id]).layoutWeight(1).height(36).fontSize(13).padding(0)
            .backgroundColor(this.goal === pos ? LIME : '#31574C')
            .fontColor(this.goal === pos ? INK : Color.White)
            .onClick(() => {
              this.cancel()
              this.goal = pos
              this.phase = -1
              this.message = '目标 · ' + PATHS[id]
              this.details = '点击运行，或打开语音说「开始」'
            })
        })
      }.width('100%')
    }.backgroundColor(INK).borderRadius(22).padding(16).width('100%')

    Row() {
      Text('探索路线').fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK)
      Blank()
      Button('看图').id('vision-run').height(30).fontSize(13).padding({ left: 9, right: 9 })
        .margin({ right: 5 }).backgroundColor('#31574C').enabled(!this.active).onClick(() => this.start(this.goal, true))
      Button('节点快跑').id('quick-run').height(30).fontSize(13).backgroundColor(INK)
        .enabled(!this.active).onClick(() => this.quickRun())
      Text('重置列表').fontColor('#307256').fontSize(14).padding(6).onClick(() => this.reset())
    }.width('100%').height(40)

    if (this.probeStep === 1) {
      Button('打开' + PATHS[GOALS[this.goal]]).id(this.probePrefix + 'route')
        .onClick(() => this.handleProbe('route')).onAppear(() => this.probe?.changed('route'))
        .onAreaChange(() => this.probe?.changed('route'))
    } else if (this.probeStep === 2) {
      Button('收藏' + PATHS[GOALS[this.goal]]).id(this.probePrefix + 'save')
        .onClick(() => this.handleProbe('save')).onAppear(() => this.probe?.changed('save'))
        .onAreaChange(() => this.probe?.changed('save'))
    } else if (this.probeStep === 3 && this.saved.includes(GOALS[this.goal])) {
      Text('已收藏' + PATHS[GOALS[this.goal]]).id(this.probePrefix + 'saved')
        .onAppear(() => this.probe?.changed('saved'))
        .onAreaChange(() => this.probe?.changed('saved'))
    }
    List({ scroller: this.scroller }) {
      LazyForEach(this.routes, (index: number) => {
        ListItem() {
          this.route(index)
        }
      }, (index: number) => 'route-' + index)
    }.id('routes').width('100%').layoutWeight(1).borderRadius(18).clip(true)
    .cachedCount(1)
    .onScrollStart(() => { this.scrolling = true })
    .onScrollStop(() => { this.scrolling = false; this.changed() })
    .onDisAppear(() => { this.scrolling = false; this.lastVisible = -1 })
    .onScrollIndex((start: number, end: number) => {
      this.firstVisible = start
      this.lastVisible = end
      this.changed()
    })
    .edgeEffect(EdgeEffect.None).scrollBar(BarState.On).backgroundColor(Color.White)

    Column({ space: 6 }) {
      Row({ space: 6 }) {
        ForEach(['感知', '滑动', '点击', '验证'], (stage: string, index: number) => {
          Column({ space: 4 }) {
            Row().width('100%').height(3).borderRadius(2)
              .backgroundColor(index <= this.phase ? '#318461' : '#D7E1D9')
            Text(stage).fontSize(11).fontColor(index <= this.phase ? INK : MUTED)
          }.layoutWeight(1)
        })
      }.width('100%')
      Text(this.message).fontSize(16).fontWeight(FontWeight.Medium).fontColor(INK).maxLines(1)
      Text(this.details).id('node-metrics').fontSize(12).fontColor(MUTED).maxLines(2)
    }.width('100%').padding({ top: 14, bottom: 10 })

    Row({ space: 10 }) {
      Button(this.listening ? '关语音' : '语音').height(48).width(92)
        .fontSize(15).backgroundColor(this.listening ? LIME : '#DFEAE0').fontColor(INK)
        .onClick(() => this.toggleVoice())
      Button(this.active ? '停止' : (this.phase === 3 ? '再跑一次' : '运行任务  →'))
        .id('run-task').height(48).layoutWeight(1).fontSize(16)
        .backgroundColor(this.active ? '#AB4435' : INK).fontColor(Color.White)
        .onClick(() => {
          if (this.active) this.cancel()
          else this.start(this.goal)
        })
    }.width('100%')
  }

  @Builder
  private device() {
    Scroll() {
      Column({ space: 15 }) {
        Text('整机控制').fontSize(24).fontWeight(FontWeight.Bold).fontColor(INK)
        Text(this.phoneStatus).fontSize(15).fontColor('#397353')
        Text('共享屏幕后在手机本地筛选候选帧，不上传。最长 60 秒，可从系统录屏提示或本页停止。')
          .fontSize(14).lineHeight(23).fontColor(MUTED)
        if (this.recording) {
          Text(this.budget).fontSize(14).fontColor(INK)
        }
        if (SYSTEM_BUILD) {
          Button(this.listening ? '关闭语音' : '语音打开设置子页').width('100%').height(40)
            .fontColor(INK).backgroundColor(LIME).onClick(() => this.toggleVoice())
          if (this.heard.length > 0) {
            Text(this.heard).fontSize(13).fontColor(MUTED)
          }
          Text('跨应用导航').fontSize(17).fontColor(INK).fontWeight(FontWeight.Medium)
          TextInput({ placeholder: '目标应用包名', text: this.targetBundle }).onChange((v: string) => this.targetBundle = v.trim())
          TextInput({ placeholder: '可选 · 先打开的上级入口', text: this.viaText }).onChange((v: string) => this.viaText = v.trim())
          TextInput({ placeholder: '要点击的入口文字', text: this.targetText }).onChange((v: string) => this.targetText = v.trim())
          TextInput({ placeholder: '新页面独有的文字', text: this.proofText }).onChange((v: string) => this.proofText = v.trim())
          Button('准备一次导航').backgroundColor(INK).width('100%').onClick(() => {
            const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext
            cancelPhoneTask(ctx.filesDir)
            this.phoneStatus = armTask(ctx.filesDir, this.targetBundle, this.targetText, this.proofText, this.viaText)
          })
          Text('确认后手动切换到目标应用，最多滚动五次，按计划点击一至两次。返回此页可取消。')
            .fontSize(13).fontColor(MUTED)
        }
        Divider().color('#DDE5DE')
        Text('在系统设置中打开').fontSize(17).fontWeight(FontWeight.Medium).fontColor(INK)
        ForEach(TASKS, (label: string) => {
          Button(label + '    →').width('100%').height(46).fontColor(Color.White).backgroundColor(INK)
            .enabled(SYSTEM_BUILD).onClick(() => { this.navigate(label) })
        })
        Text(SYSTEM_BUILD ? '任务最多执行 15 秒，返回此页取消。只导航，不修改开关。' :
          '跨应用点击和滚动需要 Full SDK 系统构建及授权。录屏授权只提供画面。')
          .fontColor(MUTED).fontSize(13).lineHeight(21)
      }.width('100%').alignItems(HorizontalAlign.Start).padding(18).backgroundColor(Color.White).borderRadius(20)
    }.layoutWeight(1).width('100%').align(Alignment.Top)
  }

  build() {
    Column() {
      Row({ space: 9 }) {
        Image($r('app.media.mark')).width(34).height(34)
        Text('SkyDive').fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK)
        Blank()
        Button('截屏实验').id('surface-lab').height(34).fontSize(13).padding({left: 9, right: 9})
          .backgroundColor('#31574C').enabled(!this.active && !this.recording && !this.listening)
          .onClick(() => { this.getUIContext().getRouter().pushUrl({ url: 'pages/SurfaceLab' }) })
        Button(this.stream).fontSize(12).height(34).padding({ left: 12, right: 12 })
          .fontColor(INK).backgroundColor(this.recording ? LIME : '#DFEAE0').onClick(() => this.toggleVideo())
      }.width('100%').height(54)
      Row({ space: 20 }) {
        ForEach(['应用内演示', '整机模式'], (name: string, i: number) => {
          Text(name).fontColor(this.phone === (i === 1) ? INK : MUTED)
            .fontSize(15).fontWeight(this.phone === (i === 1) ? FontWeight.Bold : FontWeight.Normal)
            .padding({ top: 6, bottom: 7 }).border({ width: { bottom: 2 },
              color: this.phone === (i === 1) ? '#27795B' : Color.Transparent })
            .onClick(() => {
              if (this.phone === (i === 1)) return
              this.cancel()
              this.voice.close()
              this.listening = false
              this.heard = ''
              this.phone = i === 1
            })
        })
      }.width('100%').margin({ bottom: 12 })
      if (this.phone) { this.device() }
      else {
        this.demo()
        if (this.heard.length > 0) {
          Text(this.heard).fontSize(12).fontColor(MUTED).maxLines(1).margin({ top: 6 })
        }
      }
    }.width('100%').height('100%').padding({ left: 16, right: 16, bottom: 14 })
    .backgroundColor('#F3F6F0')
  }
}




