# 混合页面截屏实验

在首页选择「截屏实验」。默认进入本地 WebView，右上角切换到 ArkUI。ARM64 实验版另有两个独立的非导出 Ability，分别运行 Flutter 的 Dart AOT 模块和 React Native for OpenHarmony 的离线 JS 包。React Native 默认展示 PNG，点 Switch to Text 可保持数字不变并改用文本组件。

数字可见后点「测量截屏和 OCR」，保持页面静止。一次点击固定采样 6 次，不轮询页面就绪状态。切换数字后可再测一组。窗口失焦或组件销毁会中止测量。采样在手机端完成，不上传图片，不保存原图。HDC 仅用于部署、操作测试页和收集指标。

## 真机结果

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
