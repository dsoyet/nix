# NixOS 基础设施

这个 Flake 管理阿里云上海 `aliyun` 和 OVH `ovh`。两台主机共享 NixOS 26.11 稳定版 nixpkgs 和 `flake.lock`，分别构建、部署及回滚。

| 入口 | 职责 |
| --- | --- |
| `.#aliyun` | UEFI 重装入口，Caddy、公网 HTTPS、Authelia/OIDC、天勤 MCP、WireGuard Portal、Syncthing 和 OSS |
| `.#ovh` | 已安装的基础 NixOS 主机、SSH 管理和后续服务部署，使用 BIOS GRUB 和 disko |

- `hosts/` 保存主机网络、引导和硬件配置。
- `modules/common/` 保存共享系统设置和 sops-nix 接入。
- `modules/services/` 保存阿里云服务定义。
- `packages/` 保存 OSSFS2 和 WireGuard Portal 软件包。
- `secrets/` 只保存 SOPS 加密 YAML。

在 x86_64 Linux 上运行 `bash scripts/verify.sh` 以求值并构建两台主机。构建 `aliyun` 需要访问私有天勤 MCP 源码；单独构建 `ovh` 无需该源码权限。

[阿里云重装](docs/aliyun-install.md) · [Portal 运维](docs/wg-portal.md) · [验证](docs/verification.md) · [架构](docs/architecture.md) · [部署](docs/deployment.md) · [密钥](docs/secrets.md) · [恢复](docs/recovery.md) · [Codex 维护规范](AGENTS.md)
