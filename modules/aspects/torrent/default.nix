{ config, pkgs, ... }:

let
  cfg          = config.pino.torrent;
  tr           = "${config.services.transmission.package}/bin/transmission-remote";
  downloadsDir = "${cfg.localDir}/downloads";
  incompleteDir = "${cfg.localDir}/incomplete";
in
{
  imports = [ ./options.nix ];

  config = {
    systemd.tmpfiles.rules = [
      "d ${cfg.localDir} 0755 ${config.pino.user.name} users -"
      "d ${downloadsDir} 0755 ${config.pino.user.name} users -"
      "d ${incompleteDir} 0755 ${config.pino.user.name} users -"
    ];

    services.transmission = {
      enable        = true;
      package       = pkgs.transmission_4;
      user          = config.pino.user.name;
      group         = "users";
      openFirewall  = true;
      settings = {
        download-dir               = downloadsDir;
        incomplete-dir             = incompleteDir;
        incomplete-dir-enabled     = true;
        rpc-bind-address           = "127.0.0.1";
        rpc-port                   = 9091;
        rpc-authentication-required = false;
      };
    };

    systemd.services.transmission.wantedBy = pkgs.lib.mkForce [];

    environment.systemPackages = [ config.services.transmission.package ];

    pino.subcommands.torrent = {
      description = "Transmission torrent client";
      commands = {
        list.description = "List torrents grouped by status";
        share.description = "Show completed and seeding torrents";
        add = { description = "Start Transmission if needed and add a torrent or magnet link"; usage = "<url|magnet>"; };
        status.description = "Show daemon status";
        start.description = "Start the Transmission daemon";
        stop.description = "Stop the Transmission daemon";
      };
      helpText = ''
        Downloads: ${downloadsDir}
        Web UI:    http://localhost:9091
      '';
      script = ''
        TR="${tr}"

        show_group() {
          local rows
          rows=$(grep -E "$2" <<< "$raw" || true)
          echo "$1"
          if [ -n "$rows" ]; then
            printf '%s\n' "$header" "$rows"
          else
            echo "  (none)"
          fi
        }

        case "''${1:-}" in
          list|share)
            if ! raw=$("$TR" -l); then
              echo "Transmission is not running. Use: pino torrent start"
              exit 1
            fi
            header=$(head -1 <<< "$raw")
            if [ "$1" = share ]; then
              show_group "Seeding / completed (shareable):" 'Seeding|Idle'
            else
              show_group "=== Downloading ===" 'Downloading|Queued'
              echo
              show_group "=== Seeding / can share ===" 'Seeding|Idle'
              echo
              show_group "=== Stopped ===" 'Stopped'
            fi
            ;;

          add)
            url="''${2:-}"
            [ -z "$url" ] && { echo "Usage: pino torrent add <url|magnet>"; exit 1; }
            if ! systemctl is-active --quiet transmission.service; then
              sudo systemctl start transmission.service || exit 1
            fi
            for attempt in {1..20}; do
              if "$TR" -l >/dev/null 2>&1; then break; fi
              if [ "$attempt" -eq 20 ]; then
                echo "Transmission RPC did not become ready; torrent was not added." >&2
                exit 1
              fi
              sleep 0.25
            done
            $TR -a "$url"
            ;;

          status)
            systemctl status transmission
            ;;

          start)
            sudo systemctl start transmission
            echo "Transmission started"
            ;;

          stop)
            sudo systemctl stop transmission
            echo "Transmission stopped"
            ;;

          *)
            echo "Usage: pino torrent list|share|add <url>|status|start|stop"
            exit 1
            ;;
        esac
      '';
      fishCompletions = ''
        complete -c pino -F -n '__fish_pino_at_path torrent add'
      '';
    };
  };
}
