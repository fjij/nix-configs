# Installation Process for NixOS on a Physical Device

1. Build the installer ISO

Run the **Images** workflow on GitHub with `image: installer`, and download the
ISO from the run's artifacts:

```sh
gh workflow run images.yml -f image=installer
gh run watch    # then: gh run download <run id>
```

Alternatively, build locally through emoji as a remote builder (needs `sudo`
to use remote builders, and the admin key from `saveAdminKeys`):

```sh
sudo nix run .#buildInstaller
```

This puts the ISO in the `result/iso` directory.

2. Create a bootable USB drive

Use a tool like [Etcher](https://etcher.balena.io) to create a bootable USB
drive from the ISO file.

After creating the drive, you can remove the `result` symlink:

```sh
rm result
```

The garbage collector will clean up the build artifacts automatically.

3. Boot from the USB drive

Plug the USB drive into the target device and boot from it. For my Beelink
devices, this can be done by pressing the `F7` key during boot to access the
device. For other devices, this might be another F key.

The installer has no desktop: plug the device into wired ethernet, and it gets
an address by DHCP and accepts SSH with the admin key. Find its IP with `ip a`
on the console (or from the router). The install itself is done remotely, in
the next step.

4. Perform a remote install

In order to install a specific NixOS configuration on the target device, you can
use the `remoteInstall` command. This command requires the IP address of the
target device, the name of the NixOS configuration to install, and the path
(within this repo) to generate the hardware configuration. The NixOS
configuration should import the generated hardware configuration, even though it
won't exist until the remote install command is run.

```sh
nix run .#remoteInstall <IP_ADDRESS> <NIXOS_CONFIG_NAME> <GENERATE_HARDWARE_CONFIG_PATH>
```

## NAS (`nas`)

The NAS keeps the OS on a boot disk managed by disko, and all data on a ZFS
pool (`tank`) that disko never touches. Reinstalling the OS is safe: the pool
is imported again at boot. Leave the TerraMaster's internal boot chip alone; it
is how you'd go back to TOS.

1. Add the secrets before installing (activation fails without them):

   ```sh
   nix run .#secretsEdit
   ```

   ```yaml
   # An ntfy topic reserved for your account, and an access token for it
   nas-ntfy-topic: <topic>
   nas-ntfy-token: tk_...
   garage-env: |
     GARAGE_RPC_SECRET=<openssl rand -hex 32>
     GARAGE_ADMIN_TOKEN=<openssl rand -base64 32>
   ```

   Subscribe to the topic in the ntfy app.

2. Boot the installer from USB using the BIOS boot override, as above.

3. In the installer, find the boot SSD with `ls -l /dev/disk/by-id` and set
   `disko.devices.disk.boot.device` in `nixos-configs/nas.nix` to it. Double
   check it is the SSD and not a data disk: disko wipes it.

4. Install, then commit the generated hardware config:

   ```sh
   nix run .#remoteInstall <ip> nas nixos-hardware/nas.nix
   ```

   On the first boot `zfs-import-tank` and `garage` fail, because the pool
   doesn't exist yet.

5. Create the pool once, on the NAS:

   ```sh
   sudo zpool create -o ashift=12 \
     -O compression=zstd -O atime=off -O xattr=sa -O acltype=posixacl \
     -O mountpoint=/tank tank /dev/disk/by-id/<data disk>
   sudo zfs create tank/garage
   sudo systemctl restart garage
   ```

   For a mirror, use `tank mirror <disk1> <disk2>`. Disks that still hold old
   partitions need `-f`; check with `lsblk -f` that they are the right ones. A single disk can later
   become a mirror with `zpool attach tank <existing> <new>`. To move to bigger
   disks, create a new pool and `zfs send -R | zfs recv` into it.

6. Set up Garage (once):

   ```sh
   sudo garage status                      # note the node id
   sudo garage layout assign -z home -c 900G <node id>
   sudo garage layout apply --version 1
   sudo garage bucket create longhorn-backups
   sudo garage key create longhorn         # save the key id and secret in 1Password
   sudo garage bucket allow --read --write longhorn-backups --key longhorn
   ```

   Longhorn's backup target is then `s3://longhorn-backups@garage/` with
   `AWS_ENDPOINTS=http://<nas ip>:3900`.

7. Test the alerts: `nas-notify test hello`, then `sudo zpool scrub tank`, which
   sends a notification when it finishes.
