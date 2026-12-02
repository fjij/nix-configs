{
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [
    ../nixos-modules

    # Make sure to use the 'calamares' version so it includes the graphical installer
    (modulesPath + "/installer/cd-dvd/installation-cd-graphical-calamares-gnome.nix")
  ];

  fjij = {
    base-system = {
      enable = true;
      useBootLoader = false;
    };
    admin-user.enable = true;
    openssh.enable = true;
    openssh.permitRootLogin = true; # Required for remote installation
  };

  # base-system and the installer CD both set a default; a live ISO has no
  # state to keep, so just use the current release.
  system.stateVersion = "26.05";

  # Use the latest kernel so we have up-to-date wifi drivers
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # ZFS is broken on the latest kernel, so let's disable it
  boot.supportedFilesystems.zfs = lib.mkForce false;
}
