{ modulesPath, ... }:
{
  imports = [
    ../nixos-modules

    # Minimal (no desktop) ISO with the latest kernel for up-to-date drivers,
    # and without ZFS, which often lags behind the latest kernel. The installer
    # only needs to get on a wired network and accept SSH: the install itself
    # runs from another machine with `remoteInstall`.
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal-new-kernel-no-zfs.nix")
  ];

  fjij = {
    base-system = {
      enable = true;
      hostName = "installer";
      useBootLoader = false;
    };
    admin-user.enable = true;
    openssh.enable = true;
    openssh.permitRootLogin = true; # Required for remote installation
  };

  # base-system and the installer CD both set a default; a live ISO has no
  # state to keep, so just use the current release.
  system.stateVersion = "26.05";
}
