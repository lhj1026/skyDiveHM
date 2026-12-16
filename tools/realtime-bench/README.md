# GPT-Realtime-2.1 屏幕与音频测试

在此目录运行，使用 Windows x64、.NET Framework 4.8 和 Node.js 26。无需 npm 依赖。每次会编译 Source.cs。

```powershell
.\run.ps1 -Mic -Seconds 10
.\run.ps1 -OnDemand -Seconds 5
.\run.ps1 -Live -Seconds 5
.\run.ps1 -Live -Mic -Seconds 10
node score.test.mjs
```

默认本地运行。-Mic 使用默认麦克风，否则循环播放本机合成的英语指令到输入流，不通过扬声器。-Live 读取 OPENAI_API_KEY，调用单独计费的 API，会将专用测试窗口的 JPEG 图片和所选音频传至 OpenAI。关闭测试窗口可停止采集。程序不点击桌面，不保存原始图像或声音。测试时间为 3 到 30 秒，建议先用 5 秒，长上下文反复请求可能显著增加费用。

可选 `-OnDemand` 保留采集和音频节奏，只在可发起推理时取最新图片，推理期间跳过图片，不补发旧图。沿用原有的每秒一次请求上限。本地模式不模拟模型等待，输出 `local-demand-result.json`，联网模式输出 `live-demand-result.json`。captured 表示进入选择器的图片，frames 和 fps 仅统计入选图片。此模式用于测发送节奏，不适合测同轮推理是否采用新帧。

每 100 毫秒重绘随机编号和绿色目标，用 PrintWindow 获取窗口客户区。客户端持续发送图片消息和 24 kHz 单声道 PCM16 音频包，关闭自动 VAD，每 500 毫秒提交一次音频。音频尾段不足 500 毫秒时只追加，未提交。每秒最多主动请求一次工具调用，上一次结束才能再请求，期间继续上传。此实验不测自主触发频率、语音理解准确率或真实点击耗时。

local-result.json 和 live-result.json 每次按模式覆盖。时间均为毫秒。captureToClientMs 包含抓图、编码和本地进程传输。requestToFirstArgsMs 和 requestToActionMs 从发起请求计至第一段和完整工具参数。validImageToActionMs 从正确识别的画面刷新计至完整参数。只接受编号与格子同时正确的 tap。

newFramesAckedDuring 表示请求后发出的新图在动作返回前收到服务端确认。validPostResponseCreated 只统计正确命中客户端收到 response.created 之后刷新画面的动作。大于零可作为同轮使用新画面的证据，需重复验证以排除猜测。服务端确认不代表模型看过画面，零命中也不能证明所有模式都不支持。小样本 P95 仅作参考。

参考 [WebSocket](https://developers.openai.com/api/docs/guides/voice-websockets) 和 [Realtime 会话](https://developers.openai.com/api/docs/guides/realtime-conversations)。
