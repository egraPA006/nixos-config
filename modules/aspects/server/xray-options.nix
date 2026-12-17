{ config, lib, ... }:
{
  options.pino.server.xray = {
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = config.pino.server.domain;
    };
    path = lib.mkOption {
      type = lib.types.strMatching "/[a-zA-Z0-9/_-]+";
      default = "/pino-xhttp";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 10080;
    };
  };
}
