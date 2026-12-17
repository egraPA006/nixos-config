{ lib, ... }:
{
  options.pino.vpn.connections = lib.mkOption {
    type = lib.types.listOf (lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9_-]{0,14}");
    default = [ ];
    description = "Named AmneziaWG client configurations provisioned on this desktop.";
  };
  options.pino.vpn.share = {
    wifiInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "WiFi interface used for VPN sharing; null detects it with NetworkManager";
    };
    connection = lib.mkOption {
      type = lib.types.str;
      default = "pino-vpn-share";
      description = "Dedicated NetworkManager hotspot connection used only by Pino VPN sharing";
    };
  };
}
