{ config, lib, ... }:
{
  options.pino.torrent.localDir = lib.mkOption {
    type = lib.types.str;
    default = "${config.pino.user.home}/torrent";
  };
}
