# Contributing to QuotaGlow

感谢你参与 QuotaGlow。项目优先接受范围明确、可验证并且不降低本地隐私标准的改动。

## 开发环境

- macOS 13 或更高版本
- Swift 6
- Xcode Command Line Tools
- 已登录并产生本地会话的兼容 AI 编程客户端

```bash
swift test --disable-sandbox
swift run --disable-sandbox
```

## 提交 Pull Request

1. 从 `main` 创建主题分支。
2. 保持改动聚焦，避免附带无关格式化。
3. 为解析、状态判断和数据映射变更补充测试。
4. 确认 `swift test --disable-sandbox` 通过。
5. 在 PR 中说明行为变化、验证方式和兼容性影响。

## 隐私要求

Issue、测试样本和截图不得包含：

- 用户消息或模型完整回复
- API Key、Cookie、访问令牌或 `auth.json`
- 私有仓库路径、客户名称或未公开代码
- 未清理的完整 AI 会话日志

需要提交解析样本时，请制作最小化、虚构并脱敏的 JSONL fixture。

## 代码风格

- 优先使用现有 SwiftUI 和数据模型模式。
- 数据源必须保持只读。
- 不添加无必要的遥测、账号系统或网络请求。
- 新功能需要兼容当前最低系统版本，或提供明确的 availability 回退。
