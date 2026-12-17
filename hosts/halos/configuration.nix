{ ... }:
{
  system.stateVersion = "25.05";

  pino.server = {
    domain = "halos.egrapa.com";
    acmeEmail = "admin@egrapa.com";
  }
  // builtins.fromJSON (builtins.readFile ./proxies.json);
}
