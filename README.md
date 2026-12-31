# DaJi iOS（Swift / SwiftUI）

按 DaJi_3.5.0.apk 功能移植的 iOS 版，越狱 / 巨魔环境用。

## 结构

```
DaJi/
  App/DaJiApp.swift        入口 + 聊天界面
  Core/AppSettings.swift   配置持久化
  Core/ChatStore.swift     消息 + 流式 + 工具循环
  LLM/LLMClient.swift      OpenAI 兼容 chat/completions + SSE
  Models/ChatModels.swift  消息/工具/provider 模型
  Tools/ToolRunner.swift   工具执行（bash/file/search/...）
  UI/SettingsView.swift    设置页
```

## provider

默认走本机反代：`http://127.0.0.1:3425/v1`，model `workbuddy/deepseek-v4.1-flash`
可在设置页改 baseURL / model / apiKey。

## 编译

Mac + Xcode 打开 `DaJi_ios.xcodeproj`（或用 SwiftPM 打开 Package.swift），
Target 选 iOS 16+，签名后安装；越狱/巨魔机器用 TrollStore 或自签。

## 能力

- AI 对话（流式 + reasoning_content）
- 工具调用：bash、read/write_file、glob/grep、fetch_url、web_search、
  screenshot、tap、swipe、type_text、press_key、launch_app、open_uri、
  wait、create_note、search_notes
- 越狱下 shell 走 /bin/sh（新越狱的 procursus 路径）
- 非越狱：bash 不可用，其余按系统 API 降级

## 越狱能力

- `UIInjection.swift`：tap/swipe/home 注入
  - 主路径 IOHIDEventSystemClient（dlopen + dlsym）
  - 备选 `/usr/bin/simulatetouch`
- 非越狱：返回明确失败信息，不静默

## 技能包

- 目录：`Documents/Skills/<name>/SKILL.md`
- `SkillManager` 扫描并注入 system prompt 的「可用技能包」清单
- 模型用 `read_file` 读取技能正文后执行

## 语音

- `Speech.swift`：AVAudioEngine 录音 + SFSpeechRecognizer 识别（zh-CN）
- `Speaker`：AVSpeechSynthesizer 朗读
