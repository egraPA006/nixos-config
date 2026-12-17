{ config, lib, ... }:
{
  options.pino.server.galene = {
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = if config.pino.server.domain == null then null else "meet.${config.pino.server.domain}";
      description = "Public Galene domain";
    };
    turnPort = lib.mkOption {
      type = lib.types.port;
      default = 1194;
      description = "Built-in Galene TURN TCP/UDP port";
    };
  };
}
