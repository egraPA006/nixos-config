{ config, lib, ... }:
{
  system.stateVersion = "25.05";

  pino = {
    vpn = {
      connections = [
        "mosk"
        "halos"
      ];
      share.wifiInterface = "wlp8s0";
    };

    provision.sshKeys = [
      {
        item = "pino-ssh-re-1-winlaptop";
        target = "${config.pino.user.home}/.ssh/winlaptop";
      }
    ];

    torrent.localDir = "/data/fast/torrent";

    musicFull = {
      localDir = "/data/fast/music-full";
      winePrefix = "/data/fast/music-full/wine-prefix-new";
    };

    guitarPro = {
      localDir = "/data/fast/guitar-pro";
      winePrefix = "/data/fast/guitar-pro/wine-prefix";
      replacementExe = "${config.pino.guitarPro.localDir}/installs/replacement/GuitarPro.exe";
    };

    artifacts = lib.genAttrs [ "music-full" "guitar-pro" "assetto-corsa" ] (_: {
      requiredMount = "/data/fast";
    });
  };

  environment.etc."systemd/sleep.conf.d/nosuspend.conf".text = ''
    [Sleep]
    AllowSuspend=no
    AllowHibernation=no
    AllowSuspendThenHibernate=no
    AllowHybridSleep=no
  '';
}
