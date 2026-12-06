# 阿里云全新安装

目标是上海 ECS。已核对线上系统为 UEFI，40 GiB 系统盘是 /dev/vda，配置通过 /dev/disk/by-id/virtio-uf61yansaa5l213vavsq 标识。新布局为 GPT、512 MiB ESP、ext4 和 systemd-boot。更换云盘或救援启动后须重新核对 by-id。

## 重装前

1. 确认阿里云控制台和救援入口可用，完成 ECS 快照并确认能恢复。按[灾难恢复](recovery.md)备份持久化状态。恢复到同一实例的 /var/lib/sops-nix/key.txt 需要 root 所有和 0600 权限。
2. 保存 Authelia SQLite、Caddy 内容和证书状态、Syncthing 配对和文件、天勤运行状态及原 SSH 主机身份。此次从空 Portal 数据库开始，不恢复旧 VPN 配置。
3. 安全组允许受限来源的 TCP 22、TCP 80/443、UDP 51820。有公网 Syncthing 同步时保留 TCP/UDP 22000。管理和内部端口 8384、8888、8787、9091、18765、18766 无需公网规则。配置 wg.dsoleaf.top 的 A 记录指向 ECS 公网地址，只有确认 IPv6 和安全组可用后才添加 AAAA。
4. 用 Linux 构建机验证两个入口。阿里云需要私有天勤源码的访问权限或精确匹配 NAR 哈希的本地源码。先建立无需旧 VPN 的 SSH 管理通道。
5. 在安装器核对主机实例、UEFI、磁盘 by-id、容量和备份。执行重装前须单独取得对指定磁盘的清除授权。

## 取得重装授权后

准备一个受权限保护的临时目录 RESTORE_ROOT，将原阿里云身份置于其中的 var/lib/sops-nix/key.txt，只恢复到同一个 ECS。密钥不应进入 checkout。可以用以下命令在首启前恢复，或在受控救援流程中离线恢复。

~~~bash
nix run github:nix-community/nixos-anywhere/1.14.0 -- \
  --flake .#aliyun \
  --extra-files "$RESTORE_ROOT" \
  --target-host "$AUTHORIZED_INSTALL_TARGET"
~~~

AUTHORIZED_INSTALL_TARGET 是实际救援系统的 SSH 用户和地址。这条命令会清空配置指向的目标盘。使用控制台核对启动，必要时离线恢复业务数据及权限，再开放服务。阿里云保留 system.stateVersion 26.05 以恢复旧服务数据，系统版本由 26.11 锁定。见 [Portal 初始化](wg-portal.md)。本次工作未授权升级现有 OVH 主机。
