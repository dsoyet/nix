# SOPS 密钥与凭据

| 文件 | 目标机器 |
| --- | --- |
| `common.yaml` | Aliyun、OVH（共享加密版本标记，用于验证两台机器的权限） |
| `aliyun.yaml`、`aliyun-wg-portal.yaml`、`aliyun-wechat.yaml` | Aliyun |
| `ovh.yaml`、`ovh-trading.json`、`ovh-ib-trading.json`、`ovh-ib-gateway.yaml` | OVH |
| `cs89-ctp.json` | CS89 |

目前共用文件和 OVH 文件只有加密的版本标记，供验证权限及后续声明实际服务凭据。阿里云文件包含从现有服务迁移的九个真实条目。每个节点的 `/var/lib/sops-nix/key.txt` 为 `root:root`、`0600`。sops-nix 使用既有身份，明确关闭新建身份和 SSH 主机密钥回退。

| 凭据 | 消费接口与权限 |
| --- | --- |
| Authelia JWT、会话、DB 加密、用户 YAML、OIDC HMAC 和签名私钥 | NixOS Authelia 原生文件参数，运行用户和组为 `authelia-main`，`0400` |
| 天勤账号 JSON | root 专用 `0400` 的源文件，systemd `LoadCredential` 为 `tianqin-mcp` 提供进程专属副本 |
| Portal OIDC、初始管理员、CSRF、会话和 DB passphrase | sops-nix 运行时模板交给 systemd `LoadCredential`，OIDC 摘要通过单独模板交给 Authelia |
| OSSFS2 配置 | `ossfs2 mount -c` 的配置文件，root 专用 `0400` |

服务器上只在 sops-nix 的运行时目录展开明文。对阿里云的迁移是在 SSH 远端进程中从原生文件读取并进行 age 传输加密，再在本机构建 VM 中以进程管道重封装为 SOPS。管理员和服务器身份私钥均未转移。网站文件、Authelia SQLite、Syncthing 设备身份、ACME 状态和 SSH 主机密钥保持在其原有运行目录，使用受控备份恢复。

Portal 的动态 WireGuard 密钥保存在加密字段的 SQLite 数据库。旧 VPN 凭据仍封存在历史 SOPS 文档中，当前配置不消费它。Portal 模板运行时插值使用 URL 安全的随机字符串，OIDC 摘要使用 Authelia 的 PBKDF2-SHA512 格式。备份恢复要保留原 Portal DB passphrase。

各目标机的独立 age 身份继续保存在原有主机路径。获授权的控制端从 Share Vault 读取对应机器备份，在受控进程内使用并验证派生公钥。生产 sops-nix 使用本机身份，Share Service Account Token 留在控制端。禁止将解密结果或私钥写入终端、日志、临时文件或 Git。

新节点独立生成 age 身份，私钥留在目标机标准位置。将其备份至 Share Vault 并验证派生公钥，再向 .sops.yaml 登记目标机器公钥。移除 recipient 时先执行 sops updatekeys，再执行 sops rotate --in-place。逐个目标身份解密核对，业务数据必须与原件一致。旧 Git 版本仍包含历史收件人配置，迁移不会改变旧版本可解密性。
