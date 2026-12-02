{
  config,
  lib,
  ...
}:
let
  cfg = config.fjij.frpc;
in
{
  options.fjij.frpc.enable = lib.mkEnableOption "FRP Client";

  config = lib.mkIf cfg.enable {
    # The unnamed instance keeps the systemd service name `frp`
    services.frp.instances."" = {
      enable = true;
      role = "client";
      settings.serverAddr = "gateway";
      settings.serverPort = 7000;
    };
  };
}
