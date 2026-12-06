# 验证报告

验证日期为 2026-12-06。生产配置、云安全组和 DNS 在验证期间未修改。

| 检查 | 结果 |
| --- | --- |
| 锁定输入 | 两台主机使用 nixpkgs 26.11 的 dd3cfcafd；Home Manager 26.11、disko 1.13.0、sops-nix 对应当前发布或上游提交。天勤私有源码使用 5ee764f0 的归档，核对 NAR 哈希后用于构建 |
| 系统构建 | flake check、两台主机求值及完整构建通过；阿里云 disko 安装脚本构建通过，未执行分区 |
| 现有服务 | Caddy 配置验证通过，Authelia 4.39.28 用两份 OIDC Client 配置和临时凭据验证通过，天勤探活用同一稳定分支的 Python MCP SDK 1.29.0 完成 MCP 初始化 |
| SOPS | 新文件通过加密状态及收件人检查，阿里云真实 age 身份可解开其封装，OVH 身份被拒绝。管理员私钥未使用 |
| 本地应急访问 | 隔离进程启动成功，匿名管理请求被拒绝，测试中 OIDC 不可用时本地应急管理员仍可登录 |
| 原生 VPN | smolvm 内以 QEMU TCG 启动 NixOS 26.11，使用原生 WireGuard 和两个隔离客户端。通过 Portal API 创建接口与 peer，下载配置及 PNG 二维码，验证互通和仅路由 VPN 网段 |
| 撤销及恢复 | 本机 NixOS 测试中，禁用后立即从内核移除，重新启用并用同一客户端配置重连成功，删除后旧配置失效。在线 SQLite 快照恢复后，两个客户端使用原配置重新连通；另行完成 age 加密、解密与应急登录恢复测试 |
| 凭据扫描 | 使用 gitleaks 扫描工作树候选内容，未报告泄漏 |

尚待在重装窗口完成：阿里云实际 UEFI 磁盘启动、真实 sops-nix 激活、云安全组及公网入站验证、wg.dsoleaf.top 的 DNS 与可信 HTTPS、Authelia 的真实浏览器双因素登录与角色映射、Windows/Android/iOS 的客户端验收、Portal 在生产重启和 NixOS 切换后的保留性。检查时 wg.dsoleaf.top 尚无 A 记录。QEMU 测试使用隔离夹具和原生内核驱动，生产 nftables 规则通过构建与静态核对，云侧数据路径未测试。
