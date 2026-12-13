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
      garage = {
        enable = true;
        # k3s-0, k3s-1, k3s-2: pods' traffic to the LAN leaves from these.
        # The cluster reaches Garage as s3.garage.svc.cluster.local, a Service
        # pointing here (github.com/fjij/cluster, apps-manifests/garage).
        lanClients = [
          "192.168.2.193"
          "192.168.2.194"
          "192.168.2.195"
        ];
        # https://s3.neon-atlas.ts.net, for everything on the tailnet
        tailscaleService = "s3";
      };
    };
  };

  system.stateVersion = "26.05";

  # Required by ZFS; must be unique per machine and never change, or the pool
  # won't import at boot.
  networking.hostId = "2fe18389";

  # A fixed LAN address, outside the router's DHCP pool (which ends at .127):
  # Longhorn in the cluster reaches Garage at 192.168.2.140:3900.
  # Takes priority over NetworkManager's automatic DHCP profile.
  networking.networkmanager.ensureProfiles.profiles.lan = {
    connection = {
      id = "lan";
      type = "ethernet";
      interface-name = "enp1s0";
      autoconnect-priority = 100;
    };
    ipv4 = {
      method = "manual";
      address1 = "192.168.2.140/24,192.168.2.1";
      dns = "192.168.2.1;";
    };
    ipv6.method = "auto";
  };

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
