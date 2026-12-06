# 配置架构与迁移

| 项目 | aliyun | ovh |
| --- | --- | --- |
| 系统源码版本 | NixOS 26.05 `597283a`；Home Manager `4ce1902` | NixOS 26.11 `dd3cfca`；disko `de57087` |
| `system.stateVersion` | `26.05` | `26.11` |
| 引导与根盘 | UEFI、systemd-boot、现有 ext4 标签布局 | BIOS GRUB、GPT BIOS 引导分区与 ext4、现有 by-id 设备 |
| 网络 | DHCP，WireGuard 在 `ens5` 做 NAT；延续云安全组边界 | systemd-networkd 和 DHCP，NixOS 防火墙开放 SSH |
| 管理账户 | `share` 在 `wheel` 中，保留现有 SSH 公钥及 sudo 行为 | 同左；禁止 root、密码及交互式认证 SSH 登录 |

阿里云原工作区已更新到 26.11，生产主机仍使用 26.05。本仓库从运行主机的原锁文件保留 `nixpkgs` 和 Home Manager 版本，使提取与升级分开。OVH 保留既有工作区锁定的系统和 disko。天勤 MCP 保留原有私有仓库提交及源码 NAR 哈希，通过 GitHub SSH 读取。sops-nix 是新增的固定版本依赖。

阿里云主机继续运行 Caddy、Authelia 和独立的天勤 MCP 私有接口、公开探活及两分钟健康检查。Syncthing 使用 WireGuard 地址提供管理界面。OSSFS2 仍手动挂载到 `/storage`，命令从 SOPS 文件读取原有参数。OVH 入口保留现有安装得到的配置和分区声明，常规系统构建与激活不会调用 disko 分区动作。

| 持久化位置 | 内容 |
| --- | --- |
| `/var/www/dsoleaf`、`/var/lib/caddy` | 网站内容与 ACME/TLS 状态 |
| `/var/lib/authelia-main` | SQLite、认证登记、通知及历史运维文件；数据库和 OIDC 凭据须配套恢复 |
| `/var/lib/syncthing` | 设备身份、设置、同步状态及在其目录下配置的数据 |
| `/var/lib/tianqin-mcp` | MCP 运行状态 |
| `/storage` | 阿里云 OSS 挂载点，数据保存在对象存储 |
| `/var/lib/sops-nix/key.txt`、`/etc/ssh` | 服务器专属 age 身份及 SSH 主机身份 |

Authelia、天勤账号、WireGuard 私钥和 OSS 配置使用 `/run/secrets`。原引导阶段临时生成 Authelia 和 WireGuard 密钥的实现已由 SOPS 替代。原 WireGuard 客户端生成助手会向终端打印私钥，新增客户端应使用本机 WireGuard 客户端或安全凭据管理工具，并只将公钥加入服务器配置。系统不再设置对所有出站 SSH 主机转发 agent 或关闭主机校验。`nh clean` 保留，删除了指向旧配置树的默认 Flake 路径。阿里云保留 Home Manager，Bash 历史移到 XDG 状态目录，旧文件由维护者按需迁移。依赖旧目录的个性化别名、桌面、旧 OVH EFI 镜像和空的阿里云镜像模块未纳入。
