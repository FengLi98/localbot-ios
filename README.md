# 本地Bot 原生 iOS 版

纯 SwiftUI 原生 App，不使用 WebView。模型、Bot、对话、插件、升级记录都保存在本机；只有调用模型接口时才联网。支持 OpenCode Go（直接连接，自动带 `x-opencode-session`），也支持任意 OpenAI 兼容接口。

## 功能

- 对话：多个 Bot、多段历史对话、流式回复、思考内容显示、停止生成。
- 模型：OpenCode Go、DeepSeek、通义千问、Kimi、硅基流动、智谱 GLM、OpenAI、自定义；可填 Base URL、API Key、模型 ID、附加请求头；可测试连接。
- 插件：内置计算器、时间、随机数、笔记；可自己编写 JavaScript 插件（JavaScriptCore 在本机执行，不联网）。
- 升级：粘贴 JSON 升级包安装或更新自定义插件，保留已有模型、Bot、对话和设置，记录升级历史。
- 设置：导出备份、导入备份、清除数据。

原生 App 不能改写自己的安装包，所以“升级”页用于安装插件升级包；App 本体更新需要重新用 GitHub Actions 编译并安装。

## 目录

- `project.yml`：XcodeGen 工程配置，GitHub Actions 会自动用它生成 `LocalBot.xcodeproj`。
- `.github/workflows/ios.yml`：在 macOS 机器上编译未签名 IPA 的 workflow。
- `LocalBot/`：全部 SwiftUI 源码。

## 编译和安装（Windows + 免费 Apple ID）

这条路线用 GitHub Actions 的 macOS 机器编译，Windows 上只用 Sideloadly 签名安装。

### 1. 准备 GitHub 仓库

1. 注册或登录 GitHub，新建一个 **Public** 仓库，例如 `localbot-ios`。公开仓库的 macOS Actions 额度免费。
2. 解压 `localbot-ios.zip`。
3. 推荐用 GitHub Desktop（Windows 版）上传：
   - 登录 GitHub Desktop，新建仓库 `localbot-ios`，选择本地文件夹。
   - 把解压出来的所有文件和文件夹（包括隐藏的 `.github`）复制进这个仓库文件夹。
   - 填写提交信息，点 Commit，再点 Publish repository，确认是 Public。
4. 如果只能用网页上传：网页上传通常看不到 `.github` 隐藏文件夹。可以先上传其他文件，然后到仓库 Actions 页面新建 workflow，把 `.github/workflows/ios.yml` 的内容粘贴进去提交。

### 2. 用 GitHub Actions 编译

1. 打开仓库的 **Actions** 页面，选择 **Build unsigned IPA**。
2. 点 **Run workflow**，等它运行完成（几分钟）。
3. 点开这次运行，在页面底部下载 artifact **LocalBot-unsigned-ipa**。
4. 解压下载的文件，得到 `LocalBot-unsigned.ipa`。

如果编译失败，把 Actions 日志里红色报错部分发出来。

### 3. Windows 上用 Sideloadly 签名安装

1. 在 Windows 上安装：
   - **Apple Devices**（Microsoft Store 搜索 Apple Devices）或 iTunes；
   - **Sideloadly**（https://sideloadly.io）。
2. 用数据线连接 iPhone 和 Windows，解锁手机并在手机上点“信任此电脑”。
3. 打开 Sideloadly：
   - 把 `LocalBot-unsigned.ipa` 拖进 IPA 一栏；
   - Apple ID 填你的 Apple ID；
   - 点 Start，按提示输入密码。
4. 如果 Apple ID 开了双重认证，需要先在 https://appleid.apple.com 生成一个 **App 专用密码**，在 Sideloadly 里填这个专用密码，不要填 Apple ID 登录密码。密码只在你自己电脑上输入。
5. iPhone 上（iOS 16 及以上）：
   - 设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启手机并确认；
   - 安装完成后，设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书（通常显示为你的 Apple ID 邮箱）。
6. 回到桌面打开“本地Bot”。

免费 Apple ID 的限制：

- 签名 **7 天后过期**，过期后 App 打不开；需要重新连 Windows 用 Sideloadly 安装一次。
- 一个免费 Apple ID 同时最多保留 3 个自签 App。
- 付费 Apple 开发者账号（$99/年）可以长期签名，也可以用 TestFlight 分发；流程需要另外配置。

## 第一次使用

1. 打开 App，点底部“模型” → 右上角“添加”。
2. 服务商选 **OpenCode Go**，接口地址会自动填成 `https://opencode.ai/inference/go/openai/v1`。
3. API Key 填 `oc_sk_…` 开头的个人 API Key，模型选一个（例如 `deepseek-v4.1-flash`），保存。
4. 点“测试连接”，成功后回到“对话”页，点小助手的“编辑”，选择刚添加的模型并保存。
5. 点“开始对话”，输入消息即可。每个对话会自动带稳定的 `x-opencode-session`。

使用其他服务商：在“模型”页选择对应预设，或选“自定义”填 Base URL、Key、模型名。附加请求头每行一个 `名称: 值`。

## 插件

- 内置插件：计算器、时间、随机数、笔记，可在“插件”页开关。
- 自定义插件：点“新建插件”，代码里定义 `function run(input, ctx)`，返回字符串结果。
- `ctx.now()` 返回当前时间；`ctx.getData(key)` / `ctx.setData(key, value)` 保存插件数据；`ctx.random()` 返回 0 到 1 的随机数。

## 升级包

在“升级”页粘贴 JSON 并点“安装升级包”。示例：

```json
{
  "app": "localbot-ios",
  "version": "1.1",
  "note": "示例：新增转大写插件",
  "plugins": [
    {
      "id": "custom-uppercase",
      "name": "转大写",
      "description": "把输入的文字全部转成大写",
      "code": "function run(input, ctx) { return String(input).toUpperCase(); }"
    }
  ]
}
```

安装后会保留已有数据，并在“升级记录”里显示。点“恢复内置”会删除自定义插件、升级记录和插件数据，保留模型、Bot 和对话。

## 数据

- 所有数据保存在 App 的本地存储中。
- “设置” → “导出备份”会生成 JSON 文件；备份包含 API Key，请妥善保管。
- 清除所有数据会删除全部模型、Bot、对话、插件和升级记录，无法恢复。
