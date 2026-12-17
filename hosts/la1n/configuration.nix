{ config, ... }:
{
  system.stateVersion = "25.05";

  pino = {
    vpn.connections = [
      "mosk"
      "halos"
    ];
    musicLite.localDir = "${config.pino.user.home}/music-lite";
  };
}
