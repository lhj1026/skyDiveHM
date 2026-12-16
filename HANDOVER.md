# SkyDive HM 开发交接

更新于 2026-12-16 · [首轮基线源码 780f1d8](https://github.com/lhj1026/skyDiveHM/tree/780f1d81f82c494bce9268501ccd05d596eec67b) · [后续增量实测](#visual)

**当前能在自有应用内提前执行部分业务操作。独立运行的普通签名应用尚未打通跨应用读树和控制。** 最终目标是在用户授权后，由手机持续感知画面和声音，模型提前规划多步，手机在每一步条件满足时执行并验证。现阶段建议先把自有应用的执行和验证做可靠，同时向华为确认跨应用准入。

## 1. 接手第一天

1. 用 DevEco Studio 26.0.1 打开仓库根目录，保持路径大小写一致。参考环境为 Windows、Public SDK 26.0.1、PowerShell 7、Node.js 26。普通版不依赖 Full SDK。用自己的开发者账号在 Project Structure → Signing Configs 配置调试签名，运行 entry。
2. 竖屏选「雪山环线」→「运行任务」，观察滚动和收藏，记录结果栏显示「窗口触摸」还是「组件回退」。重置列表，点「节点快跑」，查看结果和 HiLog 中的 `SkyNodeTrace`。已收藏时需要先重置。
3. 先跑下方离线回归，再用专用测试机复测。设备测试可能重装调试包并重置数据。系统设置测试只导航，不切换开关。不要在含私人信息的界面采集日志。

在根目录运行以下 PowerShell 命令，SDK 路径按实际安装位置修改。需要能从 PATH 调用 Node 和 ohpm。

```powershell
$env:DEVECO_SDK_HOME = 'D:\Huawei\DevEcoStudio\sdk'
ohpm.bat install
node tests/loop.cjs
node tests/system.cjs
node tools/realtime-bench/score.test.mjs
```

基线通过主包和 ohosTest 未签名构建、48 组应用内组合、12 组模拟跨应用场景及实时流计分测试。设备端请按 [README 的构建及真机命令](README.md) 分开构建两个目标。主机模拟通过不能证明手机服务已授权。

## 2. 技术方案与代码入口

| 路径 | 当前实现 | 接手时先看 |
| --- | --- | --- |
| 应用内触摸 | 按 ID 读取列表、按钮和收藏标记的 FrameNode，基于 7 个样本的 1-NN 选择点击或滑动。当前窗口触摸失败可走组件回退，已受理但无结果时避免重复点击 | [LocalAgent](entry/src/main/ets/agent/LocalAgent.ets)、[Policy](entry/src/main/ets/agent/Policy.ts)、[touch.cpp](entry/src/main/cpp/touch.cpp) |
| 应用内节点快跑 | 在已知状态图上广度优先搜索，预先得到打开路线、收藏两步。监听目标变化，共用按钮业务函数，查找新结果节点 | [Index](entry/src/main/ets/pages/Index.ets)、[Plan](entry/src/main/ets/agent/Plan.ts)、[DrawProbe](entry/src/main/ets/agent/DrawProbe.ets) |
| 整机画面和语音 | 系统授权采屏，申请 360×720、上限 30 FPS，比较 32×48 亮度样本。麦克风用于离线中文命令。手机端尚未把连续音视频送进模型 | [stream.cpp](entry/src/main/cpp/stream.cpp)、[Voice](entry/src/main/ets/agent/Voice.ets) |
| 跨应用测试 | 在设备测试运行器中通过 UITest 查找系统设置控件、点击、验证和返回。依赖测试环境 | [Phone.test.ets](entry/src/ohosTest/ets/test/Phone.test.ets) |
| 系统扩展实验 | 无障碍事件触发重读，校验包名和结果标记，可按计划导航。独立 Full SDK 工程已构建，尚未获授权实机运行 | [SkyExtension](system/SkyExtension.ets)、[隔离构建脚本](system/Stage-System.ps1) |
| 模型实验 | Windows 专用窗口连续发送 JPEG 与 PCM 音频，检查返回的工具参数，不控制桌面 | [实验说明](tools/realtime-bench/README.md) |

<a id="node-ready"></a>
## 3. 怎么判断可以进行下一步

**按动作判断所需节点和业务数据是否就绪。** 对异步请求、条件分支、复用列表或懒加载页面，当前帧布局结束后仍可能增加或替换节点。没有找到能保证未来所有内容都已构建的通用回调。也不要把树大小连续两次相同当成完成信号。

### 当前快跑如何提前执行

1. `Index.quickRun()` 生成带任务版本和路线 ID 的唯一前缀，先订阅观察事件，再切换页面状态。旧任务的回调不能推进新任务。
2. 组件 `onAppear` 或目标的 `onAreaChange` 触发 `DrawProbe.changed()`。每次重新用 `getFrameNodeById` 查本步目标，要求存在、`isAttached()` 且 `isVisible()`。前者说明已挂到主树，后者反映 visibility 属性。两者都不能证明点击能命中。
3. `NodeRun.observe()` 用锁和发送记录防重入，调用共用业务函数并回读状态。第一次执行后等待本轮的 `save` 节点。它既验证路线已打开，又是下一步的目标，因此可在同一次观察中继续收藏。最后必须看到新建的 `saved` 标记。超时 3 秒或状态不符时停止。
4. `willDraw` 仅记录当前 UIContext 中首次观察到目标时的绘制边界。有效样本须有 `ready ≤ sent ≤ effect < draw`，并且最终取得 `proof`。缺少 draw 时记为未知。这个比较只说明业务生效早于该回调，无法证明整个界面没有渲染，或结果验证也在绘制前完成。

### 扩展到其他页面时的判定规则

以下为建议的通用化规则，当前演示只实现了其中一部分。

| 动作 | 最早执行条件 | 还要检查什么 |
| --- | --- | --- |
| 自有业务操作 | 路由、数据版本、对象 ID、业务许可和前一步结果均匹配。若业务层独立于 UI，可直接调用业务方法，无需等节点生成 | 复用按钮相同的权限、校验和幂等逻辑。异步请求要等业务确认，不能把函数返回当成功 |
| 依赖当前节点的动作 | 本轮目标唯一、已挂载，数据已绑定，启用且允许操作 | 旧节点复用、加载占位、禁用按钮均应阻止执行。出现事件只唤醒检查 |
| 坐标点击或滑动 | 在当前布局完成后重读窗口坐标和实测尺寸，宽高为正，目标区域和可交互视口有交集 | 扣除裁剪和遮挡，检查焦点、触摸响应、滚动与转场。发送前再校验窗口和目标。命中不确定就等待或停止 |
| 其他应用 | 必须有授权来源提供目标窗口的可操作信息，并能验证结果 | 无法从本应用的 didLayout 推知对方进程进度。收到页面变化后应重读目标，不能假定跨应用操作早于绘制 |

建议让自有页面显式发布带页面版本和业务对象 ID 的就绪事件。任务开始先订阅再立即读一次状态，避免漏掉已存在的目标。每次数据、路由或布局变化都重查同一个条件。成功后只推进一步，若下一步也满足条件可以继续。超时、失焦、目标有歧义或用户取消时，撤销监听并作废旧计划。不要用固定休眠替代验证。

参考华为 [UIObserver 回调说明](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/arkts-apis-uicontext-uiobserver/) 和 [FrameNode 查询与属性](https://developer.huawei.com/consumer/en/doc/doccenter-capabilities/arkts-user-defined-arktsnode-framenode)。

## 4. 真机基线与复现

Mate XTs GRL-AL20，HarmonyOS 7.0.0.125，API 26，普通调试签名，`isSystemApp=false`。下表为 2026-12-16 小样本中位数，单位毫秒。各项独立取中位，不能直接相加。

| 实验 | 样本 | 测量区间 | 中位数 |
| --- | ---: | --- | ---: |
| 应用内收藏 | 10 | 节点 ready 到业务 effect | 0.269 |
| 应用内收藏 | 10 | effect 到首次观测的 willDraw | 0.266 |
| 应用内两步 | 10 | 启动到独立结果标记 proof | 32.652 |
| 系统设置 UITest | 3 | 查找「显示和亮度」 | 69.906 |
| 系统设置 UITest | 3 | 点击调用到返回 | 177.815 |
| 系统设置 UITest | 3 | 点击调用到查到「自动调节」 | 245.919 |
| 系统设置 HiTrace | 3 | 触摸释放到导航后首次布局 | 17.276 |
| 系统设置 HiTrace | 3 | 该布局到查到结果 / 发起返回 | 59.401 / 66.724 |

应用内两批各五轮，10/10 收藏操作在 willDraw 前读回业务变化，提前量 0.138–0.330 ms。直接调用业务函数，不能推导触摸注入耗时。设置测试 3/3 导航成功，点击至结果分别为 245.919、244.421、253.045 ms。布局至返回请求之间每轮有 4 个全屏 PresentFence 标记，无法归因到特定新页面像素。**跨应用尚未证明可在显示前完成下一步。**

复测时只连接一台授权设备，先在 IDE 运行 entry，再运行 PhoneNavigation 的 openDisplayPage 安装测试模块。将中文设置停在首页，确保入口可见，再回到演示应用选择雪山环线。按 README 真机命令执行。若安装目录不同，给三个 PowerShell 脚本传入 `-h` 指定 hdc.exe 路径，并同步修改命令中的 `$h`。

| 顺序 | 操作与输出（均位于本机 build 目录） |
| --- | --- |
| 1 | [Measure-Node](tests/Measure-Node.ps1) 外部驱动五轮，生成 node-device.json |
| 2 | 运行 [NodeTiming](entry/src/ohosTest/ets/test/NodeTiming.test.ets) 五轮，随后运行 [Collect-NodeTrace](tests/Collect-NodeTrace.ps1) 生成 phone-node-uitest.json |
| 3 | 启动设置并运行 [Measure-Settings](tests/Measure-Settings.ps1)，生成 phone-timing.json 和 settings-frames.log |
| 4 | [Analyze-Timing](tests/Analyze-Timing.cjs) 对齐 ACTIVE 与 mono，生成 device-timing-summary.json。设备休眠、追踪缺失或事件改名时应重采并检查时间基准 |

## 5. 系统授权与已知问题

- **普通签名读树受阻。** [AppController 探针](tests/AppControllerProbe.ets) 已从主应用移出。用已核实的系统设置窗口 ID 做前后台对照，枚举得到 37 项，焦点查询返回 -2，两个读树方法都返回字符串 `"{}"`，getUiContent 未导出。系统服务日志为 `Bundlename doesn't have permission`。不能只捕获异常，还要识别空树和无效 ID。
- **授权规则未明。** Full SDK 标注系统 API。普通应用被拒无法单独证明有固定包名白名单，系统签名是否充分也未验证。公开 ACL 渠道未查到专项申请项。[调查记录和工单草稿](system/SDK-26-UI.md) 已整理，尚未向华为提交。即使开放，序列化 ViewTree 也不等同于跨进程 FrameNode 对象。
- **无障碍覆盖不完整。** 自绘或缺少语义的区域可能没有可用子节点。无障碍扩展只在独立工程中尝试，不要把模拟测试当成系统授权。视觉识别可提供候选位置，不能赋予跨应用注入权限。
- **环境差异。** 曾遇 Windows 命令行 HDC 传包被拒而 shell 正常，已通过 DevEco Studio Run 部署。同步异常先核对工程实际路径大小写。若查不到新日志，确认测试模块、PID、轮次及 HiLog 是否已覆盖。

## 6. 实时模型实验

Windows 独立测试窗口每 100 ms 更新随机标号和目标，向 GPT-Realtime-2.1 连续发 JPEG 和 24 kHz 单声道 PCM16。每秒至多请求一次工具调用，上一轮结束后才能发下一轮。实验只校验返回参数，未在手机执行点击。

| 输入 | 画面服务端确认 | 有效指令 | 请求到完整参数，毫秒 |
| --- | --- | --- | --- |
| 麦克风 10 秒，接近静音 | 100/100，9.99 FPS | 4/4 | 1114、1720、3744、4232 |
| 合成语音 5 秒 | 50/50，9.98 FPS | 3/3 | 1217、2312、1911 |

合并中位数 1911 ms。每轮等待期间均有新图被确认，但 7 条正确指令中没有一条命中请求后刷新的画面。可以并行上传和等待结果，尚未证明同轮推理会采用后来的新帧。10 FPS 输入不能推导出每秒 10 次有效决策。音频确认也不能证明语义理解正确。

先在 [实时实验目录](tools/realtime-bench/) 运行 `./run.ps1 -Seconds 5` 做本地验证。只有显式选择 `-Live` 才会发送测试画面和音频并产生 API 费用。调试密钥仅由本机环境提供。公开仓库不得提交签名、密钥、原始音视频、控件树或设备日志。

## 7. 下一轮建议与验收

以下是建议的任务和验收门槛，尚未完成。前三项可以并行推进。

| 优先级 / 方向 | 建议改动 | 验收依据 |
| --- | --- | --- |
| P0 · ArkTS 执行 | 为 NodeRun 增加页面版本、数据就绪、禁用、超时和取消检查。把业务函数、窗口触摸、组件回退分开记录 | 覆盖延迟加载、节点复用、遮挡、重复回调、失焦和取消。每一步最多投递一次，旧任务零误触，缺结果不得报告成功 |
| P0 · 系统接入 | 按工单草稿确认系统身份、签名、包名准入及测试设备。获准后先验证只读，再在自有第二个测试应用验证动作 | 保存厂商答复和脱敏结果。验收独立运行时断开 PC 和 HDC，记录授权条件和窗口来源。无授权时明确标为受阻 |
| P0 · 时序 | 建立第二个可埋点的目标测试应用，由目标进程记录业务就绪、布局、动作生效和 willDraw。对照普通触摸与业务直调 | 每条路径建议至少 30 轮，报告成功率、缺失样本、P50/P95 和提前比例。要验证物理显示需单独的呈现证据 |
| P1 · 模型规划 | 将模型输出限制为带任务版本、目标、前置条件、预期结果和失效时间的动作序列。手机端逐步复核，状态偏离即停止并请求重规划 | 用延迟响应和乱序帧回放验证过期计划被丢弃。分开统计采集、传输、首条指令、执行和结果确认延迟 |
| P1 · 视觉补充 | 在用户授权的测试画面上比较控件树与视觉定位，先做只读评估。优先保留最新帧，限制排队 | 统计缺失节点、定位误差、帧龄和功耗。无执行权限、敏感页面或目标不唯一时停止 |

提交 PR 时请注明设备与系统版本、签名等级、执行路径、复现步骤、样本量、失败数和脱敏统计。区分真机、模拟和推断，避免把不同路径的数据混在一起。

<a id="visual"></a>
## 8. 增量交接 · 懒加载、异构控件与本地选帧

### 当前手机已实现的路径

- 路线列表已改为 [List + LazyForEach](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-layout-development-create-list/)。本例数据不可变，业务 ID 等于索引。只有列表实际挂载且可见时才尝试按索引定位，每轮最多定位一次，随后由目标挂载、区域和滚动事件唤醒。逐次按 ID 重找并核对挂载、可见性、尺寸和节点身份。动态数据应先按业务 ID 查询当前索引，分页未到时等待数据事件，不能套用旧索引。
- 列表缺失或目标行进入视口且渲染后仍无法获取控件时转入[自有窗口 OCR](entry/src/main/ets/agent/Ocr.ets)。也可点「看图」直接测试。只在新快照中识别到列表上下边界、唯一目标和同行收藏按钮后才考虑点击。缩放到最大宽度 540 像素，用更新快照核对画面，逐字节差异超过 12 则重新观察。窗口焦点、尺寸或任务版本失效时停止。仅向本进程窗口触摸一次，再识别新的「已收藏」。没有图像证据时不按预测触发事件，点击后验证失败也不重放。
- 旧版（b4e5f85）Mate XTs 初始仅见列表 0–3 项。重置后查找第 11 项，三轮均出现 saved-11，窗口触摸路径为 95、96、96 ms。这是 LocalAgent.run 内部耗时，不含调用方的 64 ms 准备等待。强制看图时将雪山环线滚动到可见位置并取消收藏，成功样本为 1820 ms，含两次 OCR 与新画面复核。目标在屏外时一次正确停止。最初全窗口识别超过时效，缩放后 ArkTS 对比又超过 100 ms，改用 C++ 对比后两次复核含取像后处理分别为 69、63 ms。小样本不能估计尾延迟。手机端未发送画面。

### Flutter、React Native、WebView 怎么接

[点击到首张有效新画面](tools/surface-lab/README.md#点击到首张有效新画面) 包含 90 次事件驱动真机测试。宿主重绘通知可能早于嵌入内容更新，尤其要检查 Flutter 和 RN 图片的旧帧。实际执行时需等待目标内容核验通过。

已在 Mate XTs 上验证自有窗口中 Flutter、React Native 和 WebView 的节点可见性与截屏识别，详见[截屏实验与逐次数据](tools/surface-lab/README.md)。下表是面向合作应用的接入建议，跨应用桥接仍需验证。宿主节点存在不能证明内部控件可操作。

| 场景 | 可改目标应用时的判断和操作 | 结果证据 |
| --- | --- | --- |
| Flutter / 自绘 | 由 Dart 侧按业务 ID 查状态。懒列表先按数据定位，已有 BuildContext 后再用 [ensureVisible](https://api.flutter.dev/flutter/widgets/Scrollable/ensureVisible.html)。自绘可补充 [semanticsBuilder](https://api.flutter.dev/flutter/rendering/CustomPainter/semanticsBuilder.html)。通过受限业务接口执行 | 数据版本更新和下一步业务标记。Key 或语义节点不保证能从 ArkUI 外部访问 |
| React Native | [FlatList](https://reactnative.dev/docs/flatlist) 按稳定 key 重新求索引，scrollToIndex 后结合 onViewableItemsChanged、布局和禁用状态，未测量项处理定位失败 | 检查最新 item key 和状态，不能沿用被复用的原生视图引用 |
| 自有 WebView | 只对可信自有页面使用 [WebviewController](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-webview-webviewcontroller/) 或页面协作接口。页面加载结束后还要看 DOM 变化、元素是否连接、可用、在视口内且未被遮挡 | 检查操作后的 DOM 或业务响应。跨域 iframe、Canvas、第三方 WebView 可能没有可用 DOM |
| 不可改的其他应用 | 优先使用已授权且可验证的语义信息。否则等用户授权采屏后的新图，目标唯一、位置稳定且有合法执行渠道才操作 | 无法确认时仅提示用户。整机采屏不赋予跨应用注入能力。当前 OCR 只适配演示列表 |

### 图像何时值得上云

手机 [FrameGate](entry/src/main/cpp/frame_gate.h) 在采屏线程复用 32×48 亮度采样，比较上帧和上次选中帧。低对比度画面跳过。第一张可用图立即入选，累计至少 4 个采样点变化才考虑更新，最短间隔 120 ms，持续运动约每 500 ms 选一次预览。候选只做计数，不保留、编码或外发像素，也不代表业务就绪。稀疏采样可能漏掉小图标，不能靠该信号决定点击。用户显式启动的「看图」独立获取快照，无需等整机采屏或选帧。

Windows 上运行 `pwsh -File tests/Test-FrameGate.ps1`，要求 DEVECO_SDK_HOME 指向 Studio 的 sdk。6 组 30 FPS、10 秒的合成输入各 300 帧，静止、持续运动、每秒一次小变化、单点噪声、间歇滚动、低对比度分别选中 1、19、11、1、11、0 帧。测试只覆盖决策逻辑，不包含抓屏和像素处理。手机开启录屏后的吞吐、功耗、P95 和漏选率仍需单独测量。

Windows [模型实验](tools/realtime-bench/README.md) 新增 `-OnDemand`。5 秒合成语音离线对照均采集 50 张图、4980 ms 音频。全量与按需模式分别序列化 50 张和 5 张，含音频的消息从 1,138,629 字节降到 410,676 字节，约减少 64%。本轮没有联网，不能从字节数推算 token 成本或云侧响应速度。

下一步建议把手机候选信号与任务需求合并。树可执行时直接推进。确需模型时只取最新且可共享的有效帧，在独立线程做裁剪、脱敏和编码。每个任务最多一个推理请求在途，旧帧不排队。返回时核对任务版本和最新画面，状态已变则丢弃。对照测试记录从新证据出现到执行的 P50/P95、漏选和误触，不允许为了省帧弱化验证。

<a id="events"></a>
## 9. 事件驱动版 · 通知来源与验证

[ChangeSignal](entry/src/main/ets/agent/Policy.ts) 用版本号保留动作发出到开始等待之间的通知。同一个任务只有一个消费者，多条通知合并后读取最新状态。任务取消关闭等待，截止时间只触发失败，不执行读树、截图或重试。保留的 15、24、42 ms 延时只用于生成手势时序。

| 路径 | 触发和处理 |
| --- | --- |
| 节点快跑 | 目标 onAppear / onAreaChange 通知后核对目标。willDraw 只记录当前步骤收到挂载通知后的绘制回调，不遍历节点。这个指标不能确定具体像素何时出现 |
| 懒加载列表 | 任务启动先观察一次。订阅目标按钮与结果标记的生命周期、区域、列表索引、滚动开始与结束。重置和坐标点击前分别等待一次 FrameCallback.onIdle，点击前重读坐标和身份。结果通知最多等 1800 ms，拒绝重复点击 |
| 窗口 OCR | 用户启动或目标页面事件到达后预约一次 onIdle。OCR 期间版本改变则丢弃旧结果。有唯一候选时再取一张新图做触摸前复核。操作后等新通知，用新画面核验。6.5 秒内无有效结果则失败。已启动的 OCR 系统调用可能晚于期限返回，过期结果不会用于点击 |
| 整机采屏 | OH_AVScreenCapture 回调处理到达的帧。状态、错误、候选帧和帧到达时的限频统计经 N-API 线程安全函数推送，队列容量为 1。ArkTS 不定时读取采集状态。候选通知只供统计，没有连接到其他应用的 OCR 或触摸 |
| 系统扩展 | 无障碍通知触发读树，动作后等待通知。查找阶段上限 2400 ms，点击证明上限 1800 ms。没有事件则保守停止。系统扩展只完成 Full SDK 构建和模拟测试 |

Mate XTs 事件版三轮雪山环线定位、触摸和结果验证均通过，LocalAgent.run 计时为 57、74、69 ms（含两次再次运行，已移除原来的 64 ms 准备延迟）。目标在屏外且页面静止，整个看图任务只出现一条 SkyOCR hit=false，超时没有额外识别或点击。目标可见时看图成功一次，耗时 1487 ms。期间结果标记的后续区域变化让第一次结果识别失效，又触发了一次读取。未实测本次录屏推送及系统扩展真机行为。

回归命令为 `node tests/loop.cjs` 和 `node tests/system.cjs`。前者模拟静止、连续通知、取消、节点缺失和点击无回应，后者核对缺少新通知时超时不增加树读取次数。异构控件若不发出这些通知，应由其宿主桥接内容变化，或使用经授权的实际新画面通知，不能凭超时推断已经就绪。
