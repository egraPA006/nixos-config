{ config, ... }:
{
  imports = [
    ./hardware.nix
    ./storage.nix
    ../../configurations/server
    ../../modules/boot/grub-bios.nix
  ];

  networking.hostName = "halos";

  system.stateVersion = "25.05";
  pino.server = {
    domain = "halos.egrapa.com";
    acmeEmail = "admin@egrapa.com";
  } // builtins.fromJSON (builtins.readFile ../../resources/halos-proxies.json);
}
