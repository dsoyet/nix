# SOPS 密钥与凭据

| 文件 | 管理员 | aliyun | ovh |
| --- | --- | --- | --- |
| `common.yaml` | 允许 | 允许 | 允许 |
| `aliyun.yaml` | 允许 | 允许 | 禁止 |
| `aliyun-wg-portal.yaml` | 允许 | 允许 | 禁止 |
| `ovh.yaml` | 允许 | 禁止 | 允许 |

目前共用文件和 OVH 文件只有加密的版本标记，供验证权限及后续声明实际服务凭据。阿里云文件包含从现有服务迁移的九个真实条目。每个节点的 `/var/lib/sops-nix/key.txt` 为 `root:root`、`0600`。sops-nix 使用既有身份，明确关闭新建身份和 SSH 主机密钥回退。

| 凭据 | 消费接口与权限 |
| --- | --- |
| Authelia JWT、会话、DB 加密、用户 YAML、OIDC HMAC 和签名私钥 | NixOS Authelia 原生文件参数，运行用户和组为 `authelia-main`，`0400` |
| 天勤账号 JSON | root 专用 `0400` 的源文件，systemd `LoadCredential` 为 `tianqin-mcp` 提供进程专属副本 |
| Portal OIDC、初始管理员、CSRF、会话和 DB passphrase | sops-nix 运行时模板交给 systemd `LoadCredential`，OIDC 摘要通过单独模板交给 Authelia |
| OSSFS2 配置 | `ossfs2 mount -c` 的配置文件，root 专用 `0400` |

服务器上只在 sops-nix 的运行时目录展开明文。对阿里云的迁移是在 SSH 远端进程中从原生文件读取并进行 age 传输加密，再在本机构建 VM 中以进程管道重封装为 SOPS。管理员和服务器身份私钥均未转移。网站文件、Authelia SQLite、Syncthing 设备身份、ACME 状态和 SSH 主机密钥保持在其原有运行目录，使用受控备份恢复。

Portal 的动态 WireGuard 密钥保存在加密字段的 SQLite 数据库。旧 VPN 凭据仍封存在历史 SOPS 文档中，当前配置不消费它。Portal 模板运行时插值使用 URL 安全的随机字符串，OIDC 摘要使用 Authelia 的 PBKDF2-SHA512 格式。备份恢复要保留原 Portal DB passphrase。

管理员按自己的 1Password 工作流向本地 SOPS 提供私钥，在可信的本地编辑器中使用 `sops edit secrets/aliyun.yaml`。关闭编辑器交换文件或使用隔离的临时目录。用 `sops filestatus` 检查文件仍为加密状态，并扫描更改。不要用不重定向的 `sops decrypt` 打印实际凭据。

新增节点时，由目标主机独立生成或提供既有 age 身份。只收集 `age-keygen -y` 输出的公钥。按职责更新 `.sops.yaml` 中相应文件的收件人并执行 `sops updatekeys`，随后确认新收件人可解密且非授权节点无法解密。更换身份时，先在独立的授权变更中添加并验证新身份，再移除旧收件人。旧 Git 版本依然包含过去的收件人配置，撤销已泄露身份还需另行评估受影响服务凭据的轮换。
