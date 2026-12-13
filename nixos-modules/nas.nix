{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.fjij.nas;
  poolRoot = "/${cfg.pool}";
  garageRoot = "${poolRoot}/garage";
  ntfyTopicPath = config.sops.secrets.nas-ntfy-topic.path;
  ntfyTokenPath = config.sops.secrets.nas-ntfy-token.path;

  # Send a push notification via ntfy: nas-notify <title> <message>
  notify = pkgs.writeShellApplication {
    name = "nas-notify";
    runtimeInputs = [ pkgs.curl ];
    text = ''
      TITLE="$1"
      MESSAGE="$2"
      curl --silent --show-error --fail --max-time 30 \
        -H "Authorization: Bearer $(cat '${ntfyTokenPath}')" \
        -H "Title: $TITLE" \
        -H "Tags: floppy_disk" \
        -d "$MESSAGE" \
        "${cfg.ntfyUrl}/$(cat '${ntfyTopicPath}')"
    '';
  };

  # smartd's `-M exec` hook: it passes the details in SMARTD_* variables
  smartdNotify = pkgs.writeShellScript "smartd-ntfy" ''
    ${lib.getExe notify} \
      "$(hostname): SMART $SMARTD_FAILTYPE on $SMARTD_DEVICESTRING" \
      "$SMARTD_FULLMESSAGE"
  '';
in
{
  # A NAS: one ZFS pool for data, kept off the boot disk so the OS can be
  # reinstalled without touching it. Disko must NOT declare the pool's disks.
  options.fjij.nas = {
    enable = lib.mkEnableOption "NAS (ZFS pool, snapshots, alerts, Garage S3)";

    pool = lib.mkOption {
      type = lib.types.str;
      default = "tank";
      description = "The ZFS data pool. Created by hand once (see INSTALL_NIXOS.md), imported at boot.";
    };

    ntfyUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://ntfy.sh";
      description = "ntfy server for alerts. The topic and access token come from the `nas-ntfy-topic` and `nas-ntfy-token` sops secrets.";
    };

    garage = {
      enable = lib.mkEnableOption "Garage S3 server, storing its data on the pool";

      lanClients = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "192.168.2.193" ];
        description = "IPv4 addresses allowed to reach the S3 API (port 3900) directly over the LAN.";
      };

      tailscaleService = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "s3";
        description = ''
          Serve the S3 API over HTTPS as this Tailscale Service, e.g. `s3` for
          https://s3.<tailnet>.ts.net. The service must be defined in the
          Tailscale admin console, and the policy must let this host serve it.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        fjij.sops.enable = true;
        sops.secrets.nas-ntfy-topic = { };
        sops.secrets.nas-ntfy-token = { };

        environment.systemPackages = [
          notify
          pkgs.smartmontools
        ];

        # ZFS. networking.hostId must be set per host.
        boot.supportedFilesystems.zfs = true;
        boot.zfs.forceImportRoot = false;
        boot.zfs.extraPools = [ cfg.pool ];

        services.zfs.autoScrub = {
          enable = true;
          interval = "monthly";
        };
        services.zfs.trim.enable = true;

        # ZED: pool problems, resilver and scrub results, via ntfy.
        # zed.rc is sourced as shell, so the topic and token are read from the
        # secrets at notify time instead of being written into the nix store.
        services.zfs.zed.settings = {
          ZED_NTFY_URL = cfg.ntfyUrl;
          ZED_NTFY_TOPIC = "$(cat ${ntfyTopicPath})";
          ZED_NTFY_ACCESS_TOKEN = "$(cat ${ntfyTokenPath})";
          # Also notify on successful scrubs, so silence means something is wrong
          ZED_NOTIFY_VERBOSE = true;
          ZED_NOTIFY_INTERVAL_SECS = 3600;
        };

        # SMART: short self-test daily at 02:00, long self-test on the 1st of
        # the month at 03:00. Problems go to ntfy.
        services.smartd = {
          enable = true;
          autodetect = true;
          defaults.autodetected = "-a -o on -s (S/../.././02|L/../01/./03) -m <nomailer> -M exec ${smartdNotify}";
        };

        # Snapshots of the whole pool: protects against deletes and overwrites,
        # including a compromised client wiping its backups.
        services.sanoid = {
          enable = true;
          templates.default = {
            hourly = 24;
            daily = 30;
            monthly = 6;
            autosnap = true;
            autoprune = true;
          };
          datasets.${cfg.pool} = {
            useTemplate = [ "default" ];
            recursive = true;
          };
        };
      }

      (lib.mkIf cfg.garage.enable {
        # GARAGE_RPC_SECRET and GARAGE_ADMIN_TOKEN, in env file format
        sops.secrets.garage-env = { };

        # A fixed uid, so file ownership on the pool survives a reinstall
        users.users.garage = {
          isSystemUser = true;
          uid = 3900;
          group = "garage";
        };
        users.groups.garage.gid = 3900;

        services.garage = {
          enable = true;
          package = pkgs.garage_2;
          environmentFile = config.sops.secrets.garage-env.path;
          settings = {
            metadata_dir = "${garageRoot}/meta";
            data_dir = "${garageRoot}/data";
            # SQLite is slower than LMDB but recovers better from unclean shutdowns
            db_engine = "sqlite";
            replication_factor = 1;
            rpc_bind_addr = "[::]:3901";
            rpc_public_addr = "127.0.0.1:3901";
            s3_api = {
              s3_region = "garage";
              api_bind_addr = "[::]:3900";
            };
            admin.api_bind_addr = "127.0.0.1:3903";
          };
        };

        # Garage's sandbox needs its directories to exist before it starts, so
        # even its own ExecStartPre can't create them. Do it in a separate unit.
        systemd.services.garage-dirs = {
          description = "Create Garage's directories on the pool";
          after = [ "zfs-mount.service" ];
          requires = [ "zfs-mount.service" ];
          # Fail rather than silently writing to the boot disk if the pool
          # didn't import. garageRoot must be its own dataset.
          unitConfig.AssertPathIsMountPoint = garageRoot;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.coreutils}/bin/install -d -o garage -g garage -m 0750 ${garageRoot}/meta ${garageRoot}/data";
          };
        };

        systemd.services.garage = {
          after = [ "garage-dirs.service" ];
          requires = [ "garage-dirs.service" ];
          unitConfig.AssertPathIsMountPoint = garageRoot;
          serviceConfig = {
            DynamicUser = false;
            User = "garage";
            Group = "garage";
          };
        };

        # S3 API over the LAN, only for the listed clients (the cluster nodes).
        # Everyone else goes through the Tailscale Service below.
        networking.firewall.extraCommands = lib.concatMapStrings (ip: ''
          iptables -A nixos-fw -p tcp --dport 3900 -s ${ip} -j nixos-fw-accept
        '') cfg.garage.lanClients;
      })

      (lib.mkIf (cfg.garage.enable && cfg.garage.tailscaleService != null) {
        # HTTPS for the S3 API on the tailnet, with a Tailscale certificate.
        # tailscaled keeps this in its state; re-applying it at boot keeps it
        # in line with this config.
        systemd.services.garage-tailscale-serve = {
          description = "Serve Garage's S3 API as Tailscale Service svc:${cfg.garage.tailscaleService}";
          after = [
            "tailscaled.service"
            "tailscaled-autoconnect.service"
            "garage.service"
          ];
          wants = [ "tailscaled-autoconnect.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe pkgs.tailscale} serve --service=svc:${cfg.garage.tailscaleService} --https=443 --yes http://127.0.0.1:3900";
          };
        };
      })
    ]
  );
}
