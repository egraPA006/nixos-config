{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.pino.server.vpn;
  awg = "${pkgs.amneziawg-tools}/bin/awg";
  awgQuick = "${pkgs.amneziawg-tools}/bin/awg-quick";
  vpnMode = pkgs.writeShellScript "pino-vpn-mode" ''
    PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.iproute2
        pkgs.gawk
        pkgs.nftables
        pkgs.procps
      ]
    }
    interface=${lib.escapeShellArg cfg.interface}
    subnet=${lib.escapeShellArg cfg.clientSubnet}
    external_override=${
      lib.escapeShellArg (if cfg.externalInterface == null then "" else cfg.externalInterface)
    }
    telemt_port=${lib.optionalString (builtins.hasAttr "telemt" config.systemd.services) (toString config.pino.server.telemt.port)}
    ${builtins.readFile ./scripts/vpn-mode.sh}
  '';
in
{
  imports = [ ./vpn-options.nix ];

  pino.provision.secrets = [
    {
      item = "pino-vpn-server-${config.networking.hostName}";
      target = cfg.configFile;
      units = [
        "amneziawg-server.service"
        "pino-vpn-mode.service"
      ];
    }
  ];

  boot.extraModulePackages = [ config.boot.kernelPackages.amneziawg ];
  boot.kernelModules = [ "amneziawg" ];
  networking.nftables.enable = true;
  networking.firewall.allowedUDPPorts = [ cfg.port ];
  networking.firewall.trustedInterfaces = [ cfg.interface ];
  environment.systemPackages = [ pkgs.amneziawg-tools ];

  systemd.services.amneziawg-server = {
    description = "AmneziaWG private server network";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${awgQuick} up ${cfg.configFile}";
      ExecStop = "${awgQuick} down ${cfg.configFile}";
    };
    unitConfig.ConditionPathExists = cfg.configFile;
  };

  systemd.services.pino-vpn-mode = {
    description = "Apply the persisted Pino VPN forwarding mode";
    after = [
      "amneziawg-server.service"
      "firewall.service"
    ];
    requires = [ "amneziawg-server.service" ];
    partOf = [
      "amneziawg-server.service"
      "firewall.service"
    ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${vpnMode} apply";
      ExecStop = "${vpnMode} cleanup";
    };
    unitConfig.ConditionPathExists = cfg.configFile;
  };

  boot.kernel.sysctl."net.ipv4.ip_forward" = 0;

  pino.subcommands.server.commands.vpn = {
    description = "Operate the AmneziaWG private network";
    commands = {
      status.description = "Show VPN service and peers";
      peers.description = "Show peer handshakes and traffic";
      logs.description = "Show recent VPN service logs";
      mode = {
        description = "Control client Internet forwarding";
        commands = {
          status.description = "Show forwarding and NAT state";
          set = {
            description = "Select the persistent forwarding mode";
            usage = "<private|egress|full>";
          };
        };
      };
    };
    helpText = ''
      private allows the server and VPN peers only. egress exposes only the
      Internet exit and blocks the server and other peers. full enables both
      peer communication and Internet NAT. The mode persists across reboots;
      the initial mode is private.
    '';
    script = ''
      case "''${1:-}" in
        status)
          sudo test -f ${lib.escapeShellArg cfg.configFile} || {
            echo "VPN config is missing: ${cfg.configFile}" >&2
            exit 1
          }
          sudo ${pkgs.coreutils}/bin/stat \
            --format='Config: %n (%U:%G %a)' ${lib.escapeShellArg cfg.configFile}
          echo "Interface: ${cfg.interface}"
          echo "UDP port:  ${toString cfg.port}"
          echo
          result=0
          systemctl status amneziawg-server --no-pager || result=1
          sudo ${awg} show ${cfg.interface} || result=1
          exit "$result"
          ;;
        peers) sudo ${awg} show ${cfg.interface} ;;
        logs) journalctl -u amneziawg-server -n 100 --no-pager ;;
        mode)
          case "''${2:-}" in
            status) sudo ${vpnMode} status ;;
            set)
              case "''${3:-}" in
                private|egress|full) sudo ${vpnMode} set "''${3}" ;;
                *) echo "Usage: pino server vpn mode set <private|egress|full>" >&2; exit 1 ;;
              esac
              ;;
            *) echo "Run 'pino server vpn mode help' for usage." >&2; exit 1 ;;
          esac
          ;;
        *) echo "Run 'pino server vpn help' for usage." >&2; exit 1 ;;
      esac
    '';
  };
}
