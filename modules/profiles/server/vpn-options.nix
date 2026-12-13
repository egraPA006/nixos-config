{ config, lib, ... }:
{
  options.pino.server.vpn = {
    interface = lib.mkOption {
      type = lib.types.str;
      default = "awg0";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 585;
    };
    externalInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Outbound VPN interface override; null detects the default IPv4 route";
    };
    clientSubnet = lib.mkOption {
      type = lib.types.str;
      default = "10.77.0.0/24";
    };
    configFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/pino/vpn/awg0.conf";
    };
  };
}
