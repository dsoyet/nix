# NixOS 基础设施

这个 Flake 管理阿里云上海 `aliyun` 和 OVH `ovh`。两台主机共享仓库和 `flake.lock`，分别构建、部署及回滚。`aliyun` 保留线上 NixOS 26.05，`ovh` 保留线上 NixOS 26.11。

| 入口 | 职责 |
| --- | --- |
| `.#aliyun` | Caddy 公网入口、Authelia/OIDC、天勤 MCP、WireGuard、Syncthing 和 OSS |
| `.#ovh` | 已安装的基础 NixOS 主机、SSH 管理和后续服务部署，使用 BIOS GRUB 和 disko |

- `hosts/` 保存主机网络、引导和硬件配置。
- `modules/common/` 保存共享系统设置和 sops-nix 接入。
- `modules/services/` 保存阿里云服务定义。
- `packages/ossfs2/` 保存现有 OSSFS2 软件包。
- `secrets/` 只保存 SOPS 加密 YAML。

在 x86_64 Linux 上运行 `bash scripts/verify.sh` 以求值并构建两台主机。构建 `aliyun` 需要访问私有天勤 MCP 源码；单独构建 `ovh` 无需该源码权限。

[架构](docs/architecture.md) · [部署](docs/deployment.md) · [密钥](docs/secrets.md) · [恢复](docs/recovery.md) · [Codex 维护规范](AGENTS.md)
