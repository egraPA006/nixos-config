{
  writeShellApplication,
  symlinkJoin,
  amneziawg-tools,
  git,
  bitwarden-cli,
  jq,
  nix,
  openssh,
  python3,
}:
let
  python = python3.withPackages (p: [ p.bcrypt ]);
  server = ../modules/aspects/server/scripts/server-secrets.py;
  vpn = ../modules/aspects/vpn/scripts/vpn-client.py;
  tool =
    name: script:
    writeShellApplication {
      inherit name;
      runtimeInputs = [
        amneziawg-tools
        git
        bitwarden-cli
        jq
        nix
        openssh
      ];
      runtimeEnv = {
        PINO_PROXY_SETTINGS = ../hosts/mosk/proxies.json;
        PINO_HALOS_PROXY_SETTINGS = ../hosts/halos/proxies.json;
        PINO_VPN_CLIENT = vpn;
        PINO_SERVER_SECRETS = server;
      };
      text = ''exec ${python}/bin/python3 ${script} "$@"'';
    };
in
symlinkJoin {
  name = "pino-server-secrets";
  meta.mainProgram = "pino-server-secrets";
  paths = [
    (tool "pino-server-secrets" server)
    (tool "pino-vpn-client" vpn)
    (tool "pino-xray-client" ../modules/aspects/vpn/scripts/xray-client.py)
  ];
}
