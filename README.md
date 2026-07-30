# QuotaGlow

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-111111?logo=apple)](https://www.apple.com/macos/)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](https://www.swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-2ea44f.svg)](LICENSE)

一个原生、开源、本地优先的 macOS 菜单栏 HUD，用来查看 AI 编程会话进度、上下文窗口、Token 构成、额度重置，以及当前轮使用的 MCP、Skills 和工具。

![QuotaGlow overview](docs/images/quotaglow-overview.png)

## 功能

- 在菜单栏直接查看上下文剩余比例和任务状态。
- 展示输入、缓存、输出与推理 Token。
- 展示额度窗口、已用比例与重置倒计时。
- 识别当前轮使用的 MCP、Skill 和本地工具。
- 提供活动时间线和最近会话摘要。
- 数据只在本机读取和处理，不需要额外登录或 API Key。
- macOS 26+ 使用原生 Liquid Glass；macOS 13-15 使用系统材质回退。

## 安装

需要 macOS 13 或更高版本，以及 Xcode Command Line Tools。

```bash
git clone https://github.com/yaoyf888/QuotaGlow.git
cd QuotaGlow
./Scripts/build-app.sh
open ./dist/QuotaGlow.app
```

开发模式：

```bash
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/ModuleCache" \
CLANG_MODULE_CACHE_PATH="$PWD/.build/ModuleCache" \
swift run --disable-sandbox
```

诊断本机数据采集：

```bash
./dist/QuotaGlow.app/Contents/MacOS/QuotaGlow --diagnose
```

构建可分发的 DMG 安装盘：

```bash
./Scripts/build-dmg.sh
open ./dist/QuotaGlow-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist).dmg
```

DMG 内包含 `QuotaGlow.app` 和 Applications 快捷方式，可直接拖拽安装；同目录还会生成 `.dmg.sha256` 校验文件。脚本生成的是本地临时签名版本；公开分发前需要使用 Developer ID 签名并完成 Apple 公证。

## 数据与隐私

- 只读打开 `~/.codex/state_*.sqlite`。
- 仅从会话 JSONL 解析事件类型、时间、Token 和 rate-limit 元数据。
- 不读取 `~/.codex/auth.json`。
- 不展示或上传用户消息、模型回复、工具参数和工具输出。
- 支持 `CODEX_HOME` 和 `CODEX_SQLITE_HOME` 环境变量。

## 指标口径

- **运行中**：最新任务尚未完成，且 5 分钟内有事件更新。
- **等待更新**：任务尚未完成，但 5 分钟内没有新事件。
- **上下文**：最近一次模型请求的 Token 数除以模型上下文窗口，是接近 `/status` 的本地估算值。
- **额度**：展示上游客户端写入的 `used_percent`、`window_minutes` 和 `resets_at`；字段缺失时不会猜测数据。

## 开发与测试

```bash
swift test --disable-sandbox
```

主要模块：

```text
Sources/QuotaGlow/
├── LocalSessionDataSource.swift # 本地 SQLite 与会话发现
├── SessionLogParser.swift     # JSONL 事件解析
├── StatusStore.swift          # 刷新和应用状态
├── Models.swift               # 数据模型
└── DashboardView.swift        # 菜单栏 HUD
```

## 兼容性说明

上游客户端没有将本地 SQLite/JSONL 字段承诺为稳定公共 API。QuotaGlow 使用只读兼容层，上游版本更新后可能需要同步调整解析逻辑。提交兼容性问题时，请勿上传包含真实对话的完整会话日志。

## 贡献

欢迎提交 Issue 和 Pull Request。开始之前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。

## 支持项目

如果 QuotaGlow 对你有帮助，可以通过以下地址支持项目维护。

### USDT

支持网络：

- Ethereum（ERC-20）
- BNB Smart Chain（BEP-20）

```text
0xc8FBe391dAD5E665eb0b30A8330abAF71714A478
```

### SOL

网络：Solana Mainnet

```text
Fqnq6PkwyfvTy7BdvmgALbnoqutmRyANYZh928h39iB2
```

### BTC

网络：Bitcoin Mainnet（Native SegWit）

```text
bc1qz6lx2mrdz3gjqmckg6wt8ll8cem8p5gzkg79s0
```

转账前请再次确认币种和网络，并建议先进行小额测试。区块链交易通常不可撤销，请勿通过其他网络向上述地址转账。

## 声明

QuotaGlow 是独立的社区项目，与任何 AI 服务厂商均无隶属、赞助或官方合作关系。文中出现的第三方名称与接口仅用于说明兼容性，其权利归各自权利人所有。

## License

[MIT](LICENSE)
