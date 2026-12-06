# 配置架构与迁移

两台主机共享稳定版 NixOS 26.11 锁文件，版本由部署窗口分别选择。aliyun 保留 system.stateVersion 26.05 及 Home Manager 状态版本，便于恢复旧服务数据。ovh 保留 system.stateVersion 26.11 和现有运行代。

| 项目 | aliyun | ovh |
| --- | --- | --- |
| 引导与根盘 | UEFI、systemd-boot、GPT ESP 和 ext4 | BIOS GRUB、GPT BIOS 引导分区和 ext4 |
| 网络 | DHCP、nftables、独立 WireGuard 私网与同接口转发 | systemd-networkd、DHCP 和 NixOS SSH 防火墙 |
| 运行职责 | Caddy、Authelia、天勤 MCP、WireGuard Portal、Syncthing 和 OSS | 基础 SSH 管理，独立部署 |

锁文件中的 nixpkgs 为 26.11 稳定分支的 dd3cfcafd。Home Manager 同步到 release-26.11，disko 与 sops-nix 使用当前可用版本。天勤源码更新至 5ee764f0，包的 FastMCP 接口继续使用同一 nixpkgs 中的 MCP SDK 1.x 维护线。已使用的 Caddy、Authelia 和 Syncthing 随稳定分支更新。

Portal 独占 WireGuard 接口及 peer。NixOS 管理进程、内核模块、nftables、OIDC 和密钥注入。新 VPN 默认只转发 10.203.47.0/24 网段内部流量；Syncthing 管理端口通过 WireGuard 防火墙范围访问。OSS 保留手动挂载。运行系统激活不会执行 disko 的分区动作。

| 持久位置 | 内容 |
| --- | --- |
| /var/www/dsoleaf、/var/lib/caddy | 网站和 TLS 状态 |
| /var/lib/authelia-main | SQLite、认证登记与通知，须与原加密凭据配套恢复 |
| /var/lib/syncthing、/var/lib/tianqin-mcp | 配对、同步设置与 MCP 运行状态 |
| /var/lib/wg-portal、/var/lib/wg-portal-backups | Portal SQLite 与 age 加密快照 |
| /storage | OSS 手动挂载点 |
| /var/lib/sops-nix/key.txt、/etc/ssh | 本机 age 身份和 SSH 主机身份 |
