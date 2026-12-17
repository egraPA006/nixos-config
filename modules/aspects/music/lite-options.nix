{ config, lib, ... }:
{
  options.pino.musicLite.localDir = lib.mkOption {
    type = lib.types.str;
    default = "${config.pino.user.home}/music-lite";
  };
}
