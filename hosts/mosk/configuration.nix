{ ... }:
{
  system.stateVersion = "25.05";

  pino.server = {
    domain = "egrapa.com";
    acmeEmail = "admin@egrapa.com";
  }
  // builtins.fromJSON (builtins.readFile ./proxies.json);
}
