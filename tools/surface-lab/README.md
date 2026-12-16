# 混合页面截屏实验

在首页选择「截屏实验」。默认进入本地 WebView，右上角切换到 ArkUI。ARM64 实验版另有两个独立的非导出 Ability，分别运行 Flutter 的 Dart AOT 模块和 React Native for OpenHarmony 的离线 JS 包。React Native 默认展示 PNG，点 Switch to Text 可保持数字不变并改用文本组件。

数字可见后选择下方模式，测试期间不要操作手机。采样在手机端完成，不上传图片，不保存原图。HDC 仅用于部署、选择测试模式和收集指标。

## 点击到首张有效新画面

2026-12-16 在 Mate XTs、HarmonyOS 7.0.0.125、API 26、1008 × 2232 应用窗口完成 90 次点击。每格列出成功次数和成功样本中从按下到第一张有效截图返回的中位数（ms）。每组三种策略各 6 次，90 次都收到宿主通知。通知模式和单帧对照分别运行在两次构建中，负载和缓存没有严格控制。

|目标|通知即截，允许后续通知|只等一次下一帧|只等一次 +32ms 帧回调|
|---|---:|---:|---:|
|ArkUI|6/6 · 37.8|6/6 · 63.1|6/6 · 99.8|
|RN 文本|6/6 · 104.2|6/6 · 49.2|6/6 · 85.0|
|WebView|3/6 · 60.6|6/6 · 64.2|6/6 · 107.1|
|RN 图片|6/6 · 129.3|0/6|6/6 · 86.9|
|Flutter|0/6|0/6|6/6 · 91.1|

通知模式中首张截图直接命中新数字的次数依次为 6、0、3、0、0。RN 的两种模式都靠后续重绘通知才命中。Flutter 的宿主每次只收到一次通知，内部绘制进度无法由宿主通知保证。下表选择各场景本轮 6/6 中位数最低的策略，列出各阶段相对按下时刻的中位数（ms）。

|目标|策略|首个通知|发起有效截图的回调|截图返回|OCR 核验完成|
|---|---|---:|---:|---:|---:|
|ArkUI|通知|8.1|8.1|37.8|236.6|
|RN 文本|下一帧|10.9|22.0|49.2|214.3|
|WebView|下一帧|11.2|26.2|64.2|257.8|
|RN 图片|+32ms|6.2|51.1|86.9|247.2|
|Flutter|+32ms|10.3|59.2|91.1|384.0|

这组数据仅覆盖本应用内的数字切换。样本量小，不能将固定延后值当作第三方应用绘制完成的保证。下一步可用经用户授权的录屏缓冲区到达事件做独立对照，测量跨应用场景下的首张新图。

每组独立点击 6 次。每次点击前只取一张基准图，端侧 OCR 定位卡片内的数字，检查当前窗口焦点、大小和目标范围。先注册窗口 `frameMetricsMeasured`，再从向本应用窗口注入按下事件之前开始计时，紧接着注入抬起。预定位、启动测试的按钮和 HDC 都在计时区间外。点击后没有定时读取控件树或图片。

- **通知** 每次收到重绘通知立即请求窗口截图，每次点击最多接受 6 个通知。截图返回即记录时间，串行 OCR 复核，可同时有多张在途截图。命中新值后关闭订阅，释放余图。
- **下一帧** 首个通知触发一次 `postFrameCallback`，只在其 `onIdle` 截图一次。
- **+32ms** 首个通知触发一次 `postDelayedFrameCallback(..., 32)`，只在其 `onIdle` 截图一次。32 ms 是调度参数，实际回调还受帧周期和线程负载影响。

1.2 秒截止定时器只关闭接收窗口，不触发采样。已发出的截图仍会完成核验。只有截图中唯一匹配的数字从 7514 变成 2638 或反向变化时才算有效。失焦、页面销毁或目标不明确会中止测试。首张有效图按截图返回时间判定，无法测量物理屏幕扫描时间。截图返回时还不知道其是否有效，在线依赖 OCR 的操作必须计入核验成本。

见[逐次记录](transitions.json)。每行的 trigger 为首个宿主通知，shots 记录被核验的候选图。notice 是触发该次截图的回调，returned 是截图返回，verified 包含缩放、OCR 排队和识别，均为相对点击起点的毫秒数。notifications 只统计已接收的事件，单次模式最多记一个。firstValidMs 为空表示没有取得新图。初版直接通知日志没有单独记录 trigger，报告以第一张图对应的通知时间恢复。

用以下命令导出本进程的测试记录。每个页面和模式只保留最后一组，未满 6 次的组会报错。

```powershell
$appPid = (hdc shell 'pidof com.example.skydivehm').Trim()
hdc shell "hilog -x -P $appPid | grep SkyTransition" | node tests/Transition-Report.cjs
```

## 静态截屏对照

点「静态」可在页面已经显示的情况下连续测量 6 张静止画面，不会注入点击。

2026-12-16，Mate XTs，HarmonyOS 7.0.0.125，API 26，同一实验版进程，窗口 1008 × 2232。各列独立计算中位数，单位为毫秒。每组均用实际显示的数字核对了 6 条识别记录。

| 页面 | 目标节点 / Inspector 中的数字 | 截屏 | 缩放 | OCR | 合计 | 正确 |
|---|---|---:|---:|---:|---:|---:|
| Flutter | 未命中 / 无 | 31.1 | 19.0 | 189.9 | 253.4 | 6/6 |
| WebView | 未命中 / 无 | 41.9 | 16.6 | 241.5 | 302.6 | 6/6 |
| RN 图片 7514 | 未命中 / 无 | 39.8 | 17.1 | 232.2 | 303.1 | 6/6 |
| RN 图片切到 2638 | 未命中 / 无 | 32.4 | 13.2 | 192.4 | 241.5 | 6/6 |
| RN 文本 2638 | 命中 / 有 | 36.3 | 12.7 | 176.1 | 227.9 | 6/6 |
| ArkUI | 命中 / 有 | 41.3 | 14.5 | 249.4 | 305.2 | 6/6 |

首次 RN 图片采样耗时 1041.3 ms，其中 OCR 占 1001.2 ms，已计入样本。样本较少，识别对象是高对比度四位数字。不能据此推断各框架性能排名、密集界面的准确率或持续吞吐量。

测量前调用一次 `getFrameNodeById('sky-inner')` 检查挂载，并在 `getFilteredInspectorTreeById('lab-card', 48)` 中查找目标数字。Web 的 DOM id、Flutter 的 ValueKey 和 RN 的 testID 在各自框架中设置。图片模式保留 RN 容器和 Image 节点，数字只存在于像素中。未命中只说明这两种宿主探测取不到目标。UITest 等其他通道仍可能看到语义信息。

计时从当前应用窗口的 `snapshot()` 开始，缩放到宽 540 像素后用 CoreVisionKit 识别，截止于返回文本。未包含页面加载、绘制等待、节点检查、图片释放、云请求或操作执行。这里测量已显示的自有窗口，跨应用录屏、事件到首张有效帧的延迟仍需另测。优先复用可读节点，图像兜底下一步可按事件截取目标区域，比较局部识别与全窗识别。

## 构建与复测

默认工程只需 DevEco Studio 和 SDK 26.0.1，包含 ArkUI、WebView，点其他入口会提示安装实验版。完整实验版需要 Windows、PowerShell 7、Git、Node.js（实测 26）、DevEco Studio 和已配置的 [Flutter OHOS](https://gitcode.com/CPF-Flutter/flutter_flutter)（实测提交 `181a030b0d0823748b6376f092402c9c71501506`）。[RNOH](https://gitcode.com/CPF-RN/ohos_react_native) 使用 npm 包 0.86.2。建议在短路径检出，先确保 flutter doctor 能识别 OHOS 工具链，并能访问 npm、pub、OHPM 及 Flutter 依赖。

在仓库根目录执行以下命令。

```powershell
pwsh -File tools/surface-lab/Stage.ps1 -StudioHome D:\Huawei\DevEcoStudio -FlutterHome D:\Huawei\flutter_sky
```

脚本生成位图、Metro bundle 和 Flutter HAR，并在独立的 `build/s-*/skyDiveHM` 下构建未签名 HAP。在 DevEco Studio 打开输出的工程目录，配置自己的自动签名后运行 entry。与默认版使用相同包名。仅修改宿主时可用 `-Artifacts build/s-上次编号` 复用已有 rn 和 sky_card 产物。修改 Dart 或 JS 后请重新生成。

取单个测试进程的日志，使用项目根目录下的报告工具。

```powershell
$appPid = (hdc shell 'pidof com.example.skydivehm').Trim()
hdc shell "hilog -x -P $appPid | grep SkyCaptureLab" | node tests/Surface-Report.cjs
```

报告保留每个场景最后一组，RN 按已知测试页的标记节点区分两种模式。切换数字前先导出上一组。[五种场景](results.json)及[图片切换后](flipped.json)的 samples 依次记录截屏、缩放、OCR、总耗时和识别码。hits 统计唯一匹配任一候选码的次数，核对新旧帧时要与预期码逐条比较。没有记录其他 OCR 文本。
