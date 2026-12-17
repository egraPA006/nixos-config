{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.pino.server.telemt;
in
{
  imports = [
    ./telemt-options.nix
    (import ./proxy-service.nix {
      inherit config lib pkgs;
      name = "telemt";
      package = pkgs.telemt;
      arguments = "";
      settings = { inherit (cfg) port tlsDomain; };
    })
  ];
  assertions = [
    {
      assertion =
        cfg.port > 1024
        && !builtins.elem cfg.port (
          [ 8443 ]
          ++ lib.optional (config.pino.server ? xray) config.pino.server.xray.port
          ++ lib.optional (config.pino.server ? galene) config.pino.server.galene.turnPort
        );
      message = "telemt requires its own non-privileged TCP port";
    }
  ];
  networking.firewall.allowedTCPPorts = [ cfg.port ];
}
