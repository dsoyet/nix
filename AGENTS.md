# 维护规范

- 使用 Flakes 和 NixOS 原生模块。保持 `aliyun` 与 `ovh` 独立。只在两台主机真实复用时抽取公共模块。
- 保留硬件设置、`system.stateVersion` 和已锁定版本。升级应由独立任务明确提出，并单独验证。
- 验证时运行 `nix flake check`，求值并构建两台主机的 `config.system.build.toplevel`。报告实际执行的命令及未验证的环节。源码覆盖仅可用于验证锁文件中精确相同的内容，并核对 NAR 哈希。
- Git 命令必须使用当前 Codex Project 根目录的 `.gitconfig`。在同一 shell 设置 `GIT_CONFIG_GLOBAL` 为其绝对路径及 `GIT_CONFIG_NOSYSTEM=1`。仓库目录与 Codex Project 根目录各有独立含义。提交前检查生效的作者与提交者身份。配置缺失或身份冲突时暂停 Git 写入。
- 提交前使用 gitleaks 或等效方法扫描最终文件和提交。远端为公开仓库，只提交明文配置中的非敏感数据，以及 SOPS 加密后的实际凭据。
- SOPS 只为实际消费密文的目标机器加密。各服务器的 age 私钥由 root 保存在本机 `/var/lib/sops-nix/key.txt`，备份集中登记在 Share Vault。控制端在获得授权后可在受控进程内使用对应备份。禁止将私钥或明文写入 Git、Nix Store、日志、命令参数、会话或临时文件。生产运行使用本机身份，不依赖 1Password。
- 应用通过 sops-nix 和服务原生文件接口读取凭据。systemd `LoadCredential` 的源文件保持 root 专用。凭据迁移只能由受控进程处理，失败时仅输出文件名或错误类别。
- 生产上的部署、服务重启、网络或防火墙修改、密钥轮换、格式化及重装，都要求用户明确授权。构建验证使用隔离环境。经授权执行 disko 前须单独核对目标设备。
