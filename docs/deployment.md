# 构建与部署

使用具备 Nix Flakes 的 x86_64 Linux。Windows 可复用本机 smolvm。构建端不需要服务器的 age 私钥。单独构建 `ovh` 时无需私有天勤源码的读取权限。构建 `aliyun` 时，为 `git@github.com` 配置已授权读取 `dsoyet/tianqin-mcp` 的 SSH 身份及已校验的主机公钥。CI 可以使用只读 deploy key。不要把凭据写进仓库、Flake URL 或 Nix 设置。

```bash
bash scripts/verify.sh

nix eval .#nixosConfigurations.aliyun.config.system.build.toplevel.drvPath
nix eval .#nixosConfigurations.ovh.config.system.build.toplevel.drvPath

nix build .#nixosConfigurations.aliyun.config.system.build.toplevel
nix build .#nixosConfigurations.ovh.config.system.build.toplevel
```

如果构建机没有私有 GitHub SSH 访问，可使用从同一提交取得的可信源码目录进行验证。先用 `nix hash path` 对照 `flake.lock` 中 `tianqin-mcp-src.locked.narHash`，再运行 `bash scripts/verify.sh --override-input tianqin-mcp-src path:/path/to/source`。保留原锁文件和私有 Git 地址。

获得生产部署授权后，先备份相关持久化数据并保存上一代系统入口。从对应目标服务器的独立 checkout 运行：

```bash
sudo nixos-rebuild dry-activate --flake .#aliyun
sudo nixos-rebuild dry-activate --flake .#ovh
```

每条命令只在其对应目标上执行。取得部署授权、确认 sops-nix 的本机 age 身份及检查 dry-activate 输出后，再按主机分别运行 `sudo nixos-rebuild switch --flake .#<host>`。建议先验证 OVH 的 SSH、网络和根盘，再验证阿里云 Caddy、Authelia 登录与 Discovery、天勤健康检查、WireGuard 和 Syncthing。检查前维持一条管理会话和云控制台恢复通道。

本次阿里云从旧版配置迁移的首选流程见[全新安装](aliyun-install.md)。不要经旧 WireGuard SSH 会话直接替换网络。OVH 的实际部署需要单独授权。

OSS 维持手动挂载。若需要重新挂载，按运维流程先确认 `/storage` 使用状态，再运行 `sudo mount-aliyun-oss`。它使用 `/run/secrets/ossfs2-config`，已挂载时直接返回。人工处理过去留在 `/etc/ossfs2.conf` 的明文前，请确认现有挂载与回滚依赖，并准备受控备份。

构建结果可以验证配置及软件包闭包。实际激活、服务重启和 SSH 可达性仍需在已授权的部署中验证。

## Cloud115

Aliyun 的 `cloud.service` 直接执行声明式构建的唯一 `cloud-server` 二进制。更新时在 `modules/services/cloud.nix` 固定 Cloud 源提交和解包哈希。确认 systemd 只有一个 Cloud 进程、私有 WAMP 端口只在 WireGuard 地址监听、MCP 公网入口拒绝无令牌访问。Cloud 的 OAuth 客户端与现有应用共用 Authelia。活跃服务另见 [Cloud115 运维文档](https://github.com/dsoyet/cloud/blob/main/resource-gateway/README.md)。
