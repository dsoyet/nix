{
  boot.loader.grub.enable = true;

  disko.devices.disk.main = {
    type = "disk";
    # 正常启动时的 OVH 系统盘。在临时安装器中确认它仍指向 40 GiB 目标盘。
    device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0-0-0-0";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "2M";
          type = "EF02";
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
