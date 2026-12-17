#!/usr/bin/env bash
# pino vpn — named AmneziaWG connections and explicit WiFi sharing
set -euo pipefail

config_dir=/etc/amneziawg
marker=/var/lib/amneziawg/autostart
share_table=pino_vpn_share
share_state=/run/pino-vpn-share

valid_name() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,14}$ ]]; }

proxy_off() {
  "$GSETTINGS" set org.gnome.system.proxy mode none
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/pino/chromium-proxy"
}

connections() {
  local config
  shopt -s nullglob
  for config in "$config_dir"/*.conf; do
    basename "${config%.conf}"
  done
}

select_name() {
  local requested="${1:-}"
  local -a available
  if [ -n "$requested" ]; then
    valid_name "$requested" || { echo "Invalid VPN connection name: $requested" >&2; return 1; }
    [ -f "$config_dir/$requested.conf" ] || { echo "VPN connection is not installed: $requested" >&2; return 1; }
    printf '%s\n' "$requested"
    return
  fi
  mapfile -t available < <(connections)
  case "${#available[@]}" in
    0) echo "No VPN configurations are installed." >&2; return 1 ;;
    1) printf '%s\n' "${available[0]}" ;;
    *) echo "Several VPN connections exist; specify one: ${available[*]}" >&2; return 1 ;;
  esac
}

stop_active() {
  local unit
  while read -r unit; do
    [ -n "$unit" ] || continue
    sudo systemctl stop "$unit"
  done < <(systemctl list-units --type=service --state=active --plain --no-legend 'amneziawg@*.service' | awk '{print $1}')
}

guard_apply() { sudo "$VPN_GUARD" apply "$1"; }
guard_clear() { sudo "$VPN_GUARD" clear; }
guard_restore() {
  local vpn
  if vpn="$(active_connection 2>/dev/null)"; then
    guard_apply "$vpn"
  elif ! sudo test -e "$marker"; then
    guard_clear
  fi
}

active_connection() {
  local unit name
  mapfile -t units < <(systemctl list-units --type=service --state=active --plain --no-legend 'amneziawg@*.service' | awk '{print $1}')
  [ "${#units[@]}" -eq 1 ] || { echo "VPN sharing requires exactly one active connection." >&2; return 1; }
  unit="${units[0]}"
  name="${unit#amneziawg@}"
  printf '%s\n' "${name%.service}"
}

wifi_interface() {
  if [ -n "${VPN_SHARE_WIFI:-}" ]; then
    printf '%s\n' "$VPN_SHARE_WIFI"
  else
    nmcli -t -f DEVICE,TYPE device status | awk -F: '$2 == "wifi" { print $1; exit }'
  fi
}

share_stop() {
  local active_profiles
  active_profiles="$(nmcli -g NAME connection show --active)" || return 1
  if grep -Fxq -- "$VPN_SHARE_CONNECTION" <<< "$active_profiles"; then
    nmcli connection down "$VPN_SHARE_CONNECTION" >/dev/null || return 1
  fi
  sudo nft -f - <<< "destroy table inet $share_table" || return 1
  if sudo test -f "$share_state/ip_forward"; then
    previous="$(sudo cat "$share_state/ip_forward")"
    [[ "$previous" =~ ^[01]$ ]] && sudo sysctl -w "net.ipv4.ip_forward=$previous" >/dev/null
  fi
  sudo rm -f "$share_state/ip_forward" "$share_state/wifi"
  sudo rmdir "$share_state" 2>/dev/null || true
  guard_restore
}

share_start() {
  local vpn wifi previous
  vpn="$(active_connection)"
  wifi="$(wifi_interface)"
  [[ "$vpn" =~ ^[A-Za-z0-9_.-]{1,15}$ ]] || { echo "Invalid VPN interface: $vpn" >&2; return 1; }
  [[ "$wifi" =~ ^[A-Za-z0-9_.-]{1,15}$ ]] || { echo "Cannot determine a safe WiFi interface." >&2; return 1; }
  nmcli -g NAME connection show "$VPN_SHARE_CONNECTION" >/dev/null 2>&1 || {
    echo "NetworkManager connection is missing: $VPN_SHARE_CONNECTION" >&2
    echo "Create a dedicated WiFi hotspot with that name, then retry." >&2
    return 1
  }

  [ "$(nmcli -g ipv4.method connection show "$VPN_SHARE_CONNECTION")" = shared ] || {
    echo "The hotspot needs NetworkManager IPv4 method shared for ordinary Internet after VPN disconnect." >&2
    return 1
  }
  share_stop
  previous="$(sysctl -n net.ipv4.ip_forward)"
  sudo install -d -m 0700 "$share_state"
  printf '%s\n' "$previous" | sudo tee "$share_state/ip_forward" >/dev/null
  printf '%s\n' "$wifi" | sudo tee "$share_state/wifi" >/dev/null
  sudo nft -f - <<EOF
table inet $share_table {
  chain forward {
    type filter hook forward priority -20; policy accept;
    iifname "$wifi" oifname "$vpn" accept
    iifname "$vpn" oifname "$wifi" ct state established,related accept
    iifname "$wifi" drop
    oifname "$wifi" drop
  }
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    iifname "$wifi" oifname "$vpn" masquerade
  }
}
EOF
  guard_apply "$vpn"
  sudo sysctl -w net.ipv4.ip_forward=1 >/dev/null
  if ! nmcli connection up "$VPN_SHARE_CONNECTION" ifname "$wifi"; then
    share_stop
    return 1
  fi
  printf 'Sharing VPN %s over %s using %s\n' "$vpn" "$wifi" "$VPN_SHARE_CONNECTION"
}

case "${1:-}" in
  server)
    [ "${2:-}" = mode ] || { echo 'Usage: pino vpn server mode <mosk|halos> [private|egress|full]' >&2; exit 1; }
    host="${3:-}"
    case "$host" in mosk|halos) ;; *) echo 'Host must be mosk or halos.' >&2; exit 1 ;; esac
    case "${4:-}" in
      '') [ "$#" -eq 3 ] || exit 1; exec pino host "$host" server vpn mode status ;;
      private|egress|full) [ "$#" -eq 4 ] || exit 1; exec pino host "$host" server vpn mode set "$4" ;;
      *) echo 'Mode must be private, egress, or full.' >&2; exit 1 ;;
    esac
    ;;
  list)
    echo 'AWG:'
    selected="$(sudo cat "$marker" 2>/dev/null || true)"
    printf '%-18s %-10s %s\n' CONNECTION ACTIVE AUTOSTART
    while IFS= read -r name; do
      active=no; autostart=no
      systemctl is-active --quiet "amneziawg@$name.service" && active=yes
      [ "$selected" = "$name" ] && autostart=yes
      printf '%-18s %-10s %s\n' "$name" "$active" "$autostart"
    done < <(connections)
    echo 'Xray:'
    sudo "$PINO_TUNNEL" list xray
    ;;
  connect)
    kind="${2:-}"
    case "$kind" in
      awg|xray) name="${3:-}" ;;
      '')
        echo 'AWG:'; connections
        echo 'Xray:'; sudo "$PINO_TUNNEL" list xray
        [ -t 0 ] || { echo 'Specify <awg|xray> <name>.' >&2; exit 1; }
        read -r -p 'Type (awg/xray): ' kind
        read -r -p 'Connection name: ' name
        case "$kind" in awg|xray) ;; *) echo 'Invalid connection type.' >&2; exit 1 ;; esac
        ;;
      *) name="$kind"; kind=awg ;;
    esac
    valid_name "$name" || { echo 'Specify a valid connection name.' >&2; exit 1; }
    if [ "$kind" = awg ]; then
      [ -f "$config_dir/$name.conf" ] || { echo "VPN connection is not installed: $name" >&2; exit 1; }
    else
      sudo test -f "/etc/pino/xray-client/$name.json" || { echo "Xray connection is not installed: $name" >&2; exit 1; }
    fi
    proxy_off
    share_stop
    sudo "$PINO_TUNNEL" disconnect
    stop_active
    sudo rm -f "$marker"
    if [ "$kind" = awg ]; then
      sudo install -d -m 0700 /var/lib/amneziawg
      printf '%s\n' "$name" | sudo tee "$marker" >/dev/null
      sudo chmod 0600 "$marker"
      sudo systemctl start "amneziawg@$name.service"
      guard_apply "$name"
    else
      sudo "$PINO_TUNNEL" connect xray "$name"
      guard_clear
    fi
    echo "VPN connection active: $kind $name"
    ;;
  disconnect)
    name="${2:-all}"
    proxy_off
    if [ "$name" = all ]; then
      sudo "$PINO_TUNNEL" disconnect
      sudo rm -f "$marker"
      stop_active
    else
      valid_name "$name" || { echo "Invalid VPN connection name: $name" >&2; exit 1; }
      sudo "$PINO_TUNNEL" disconnect awg "$name"
      selected="$(sudo cat "$marker" 2>/dev/null || true)"
      [ "$selected" != "$name" ] || sudo rm -f "$marker"
      sudo systemctl stop "amneziawg@$name.service"
    fi
    if ! sudo test -e "$marker"; then
      # NetworkManager keeps the AP and supplies ordinary shared-mode NAT.
      # Release the VPN-only forwarding policy only on explicit disconnect.
      sudo nft -f - <<< "destroy table inet $share_table"
    fi
    guard_restore
    ;;
  status)
    sudo "$PINO_TUNNEL" status
    name="${2:-}"
    if [ -n "$name" ]; then
      valid_name "$name" || { echo "Invalid VPN connection name: $name" >&2; exit 1; }
      systemctl status "amneziawg@$name.service" --no-pager
    else
      systemctl list-units --all --plain 'amneziawg@*.service'
      echo
      sudo awg show
    fi
    ;;
  split)
    proxy_marker="${XDG_CONFIG_HOME:-$HOME/.config}/pino/chromium-proxy"
    case "${2:-}" in
      on|chromium)
        if active_connection >/dev/null 2>&1; then
          echo 'Split modes apply to Xray only; AWG uses its own routes.' >&2
          exit 1
        fi
        systemctl is-active --quiet pino-tunnel.service || { echo 'Connect Xray first.' >&2; exit 1; }
        "$GSETTINGS" set org.gnome.system.proxy mode none
        if [ "$2" = on ]; then
          rm -f "$proxy_marker"
          "$GSETTINGS" set org.gnome.system.proxy.http host ''
          "$GSETTINGS" set org.gnome.system.proxy.https host ''
          "$GSETTINGS" set org.gnome.system.proxy.socks host '127.0.0.1'
          "$GSETTINGS" set org.gnome.system.proxy.socks port 10808
          "$GSETTINGS" set org.gnome.system.proxy mode manual
        else
          mkdir -p "$(dirname "$proxy_marker")"
          : > "$proxy_marker"
        fi
        echo 'Proxy mode updated.'
        ;;
      off)
        proxy_off
        echo 'Proxy disabled.'
        ;;
      *) echo 'Usage: pino vpn split <on|off|chromium>' >&2; exit 1 ;;
    esac
    ;;
  share)
    case "${2:-}" in
      start) share_start ;;
      stop) share_stop ;;
      status)
        nmcli connection show --active "$VPN_SHARE_CONNECTION" || true
        echo
        sudo nft list table inet "$share_table" 2>/dev/null || echo "VPN sharing is inactive"
        ;;
      *) echo "Run 'pino vpn share help' for usage." >&2; exit 1 ;;
    esac
    ;;
  *) echo "Run 'pino vpn help' for usage." >&2; exit 1 ;;
esac
