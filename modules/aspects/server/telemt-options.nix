{ config, lib, ... }:
{
  options.pino.server.telemt = {
    publicHost = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = if config.pino.server.domain == null then null else "vpn.${config.pino.server.domain}";
      description = "Public endpoint used by Telegram clients.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 2443;
    };
    tlsDomain = lib.mkOption {
      type = lib.types.strMatching "[a-zA-Z0-9.-]+";
      default = "www.microsoft.com";
      description = "Real HTTPS masking target; changing it invalidates client links.";
    };
  };
}
