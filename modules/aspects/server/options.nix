{ lib, ... }:
{
  options.pino.server = {
    domain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Public base domain served by this host";
    };
    acmeEmail = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Contact address used for ACME certificate issuance";
    };
  };
}
