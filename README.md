# SnapAloud

macOS 菜单栏应用：截图识别文字，或者把截图、剪贴板里的文字读出来。需要 macOS 14 以上、Apple 芯片。

| 功能 | 默认快捷键 | 结果 |
|---|---|---|
| 截图复制 | `⌘⇧6` | 识别结果写入剪贴板，默认 LaTeX |
| 截图朗读 | `⌘⌥6` | 弹出窗口显示文字，自动朗读 |
| 朗读剪贴板 | `⌘⌥T` | 弹出窗口显示文字，自动朗读 |

截图时按 `Esc` 或单击取消，识别时再按一次快捷键取消。朗读窗口里可以暂停、重播、复制、编辑后重读，按 `Esc` 关闭并停止播放。

## 安装

1. 从 [Releases](https://github.com/xiaofeifeiovo/snapaloud/releases/latest) 下载 DMG，打开后把 SnapAloud 拖进“应用程序”。
2. 打开应用。它没有苹果开发者签名，第一次会被系统拦截：关掉提示，到“系统设置 → 隐私与安全性”底部点“仍要打开”。
3. 第一次截图时，按系统提示允许录制屏幕，再重新打开应用。

也可以自己构建，只需要 Xcode 命令行工具（`xcode-select --install`）：

```bash
./build.sh   # 生成 dist/SnapAloud.app
```

## 设置

首次启动会打开设置窗口，填好 OCR 和 TTS 的 key 就能用。装过旧的 Screenshot OCR 或 TTS Tool 的话，会自动导入其中的 key 和模型。

- **OCR：** 任何支持图片输入的 OpenAI 兼容接口。
- **TTS：** 二选一。
  - 千问直连：阿里云百炼的接口。
  - OpenAI 兼容：调用 `/audio/speech`，默认 OpenRouter，可以改成别的服务。
- 设置保存在 `~/Library/Application Support/SnapAloud/config.json`，里面有明文 key，只有当前用户能读写。

截图和文字只发给你配置的服务。

## 公式怎么读

短公式读成口语，长公式换成停顿，窗口里始终完整显示。

- 能完整转成口语，并且中文不超过 15 个字、英文不超过 10 个词，就读出来。例如 `$x^2$` 读作“x 的平方”。
- 内容复杂的根号、括号会读明白边界。例如 `$\sqrt{a+b}$` 读作“根号下 a 加 b”，`$\sqrt{a}+b$` 读作“根号 a 加 b”。
- 否则跳过：行内公式短暂停顿，独立成行的公式停 0.6 秒。
- 上限可以在“设置 → 通用”里改。

网址读作“链接”。

## 开发

```bash
./test.sh    # 文字处理、接口解析和配置的测试，不联网
./build.sh   # 构建并签名
./package.sh # 打包成 DMG，用于发布
```

```text
Sources/App/       入口、菜单栏、快捷键、屏幕提示
Sources/Capture/   框选和截屏
Sources/OCR/       OCR 接口和提示词
Sources/Text/      公式识别、口语转换、排版清理、分段
Sources/Speech/    两个 TTS 服务和播放器
Sources/Reader/    朗读窗口
Sources/Theme/     配色和共用控件（网页部分的颜色在 Resources/web/reader.css）
Sources/Settings/  设置和旧配置导入
Resources/web/     渲染页，附带 KaTeX 0.19.1 和 markdown-it 15.2.0（MIT）
```

想让更多公式能读出来，改 `Sources/Text/MathSpeaker.swift` 里的词表，并在 `Tests/MathTests.swift` 里加例子。`Tests/ReviewTests.swift` 会枚举两千多个小公式，检查有没有含义不同却读得一样的。

设计说明见 `PLAN/`。

## 许可证

[MIT](LICENSE)。自带的 KaTeX 和 markdown-it 也是 MIT，许可证在 `Resources/web/` 里。
