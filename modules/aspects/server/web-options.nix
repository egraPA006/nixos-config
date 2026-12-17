{ config, lib, ... }:
{
  options.pino.server.web = {
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = config.pino.server.domain;
    };
  };
}
