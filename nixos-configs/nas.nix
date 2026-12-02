{ inputs, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    ../nixos-modules
    ../nixos-hardware/nas.nix
  ];

  fjij = {
    base-system = {
      enable = true;
      useBootLoader = true;
      hostName = "nas";
    };
    admin-user.enable = true;
    openssh.enable = true;
    tailscale.enable = true;
    nas = {
      enable = true;
      garage.enable = true;
    };
  };

  system.stateVersion = "26.05";

  # Required by ZFS; must be unique per machine and never change, or the pool
  # won't import at boot.
  networking.hostId = "2fe18389";

  # Boot disk only. The data disks are deliberately NOT here: a reinstall runs
  # disko, and anything declared here gets wiped.
  disko.devices.disk.boot = {
    # The 240GB WD Green SSD. Use the by-id path, never /dev/sdX: bay order
    # isn't stable and the wrong disk gets wiped.
    # `tank` is a mirror of the two 1TB drives, which are not managed here:
    #   ata-ST1000DM010-2EP102_Z9AREWCA (Seagate HDD)
    #   ata-WDC_WDS100T2B0A_185104421571 (WD Blue SSD)
    device = "/dev/disk/by-id/ata-WDC_WDS240G2G0A-00JH30_181141801896";
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          type = "EF00";
          size = "1G";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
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
