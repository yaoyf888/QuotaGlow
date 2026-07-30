# Security Policy

## Supported Version

安全修复只保证覆盖最新发布版本。

## Reporting a Vulnerability

公开仓库建立后，请优先使用 GitHub Private Vulnerability Reporting。若暂时无法使用，请通过仓库所有者公开的安全联系地址报告，不要在公开 Issue 中披露利用细节、凭证或真实会话数据。

报告应包含：

- 受影响版本和 macOS 版本
- 最小复现步骤
- 潜在影响
- 已做过的数据脱敏说明

## Security Boundaries

QuotaGlow 只读访问本机 AI 会话状态与元数据。项目不应读取认证文件、上传会话内容或执行来自日志的数据。任何改变这些边界的提交都需要单独的安全审查。
