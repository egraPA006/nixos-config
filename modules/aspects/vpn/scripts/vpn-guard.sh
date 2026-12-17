set -euo pipefail
table=pino_vpn_guard

clear() {
  nft delete table inet "$table" 2>/dev/null || true
}

apply() {
  local interface="$1"
  [[ "$interface" =~ ^[A-Za-z0-9_.-]{1,15}$ ]] || {
    echo "Invalid VPN interface: $interface" >&2
    return 1
  }
  # Permit the encrypted transport on the uplink, including after a
  # handshake timeout. Plain applications cannot set this socket mark.
  local mark wifi forward_rule=""
  if [ -f /run/pino-vpn-share/wifi ]; then
    read -r wifi < /run/pino-vpn-share/wifi
    [[ "$wifi" =~ ^[A-Za-z0-9_.-]{1,15}$ ]] || return 1
    forward_rule="iifname \"$wifi\" oifname \"$interface\" accept"
  fi
  mark="$(awg show "$interface" fwmark)"
  if [ "$mark" = off ]; then
    mark=0x50494e4f
    awg set "$interface" fwmark "$mark"
  fi
  nft -f - <<EOF
destroy table inet $table
table inet $table {
  chain output {
    type filter hook output priority -15; policy drop;
    oifname { "lo", "$interface" } accept
    meta l4proto udp meta mark $mark accept
    udp sport 68 udp dport 67 accept
    udp sport 546 udp dport 547 accept
    icmpv6 type { nd-router-solicit, nd-neighbor-solicit, nd-neighbor-advert } accept
    ct direction reply accept
  }
  chain forward {
    type filter hook forward priority -15; policy accept;
    $forward_rule
    oifname "$interface" drop
  }
}
EOF
}

case "${1:-}" in
  apply) apply "${2:-}" ;;
  apply-marker)
    marker=/var/lib/amneziawg/autostart
    if [ -s "$marker" ]; then
      interface="$(cat "$marker")"
      if systemctl is-active --quiet "amneziawg@$interface.service"; then
        apply "$interface"
      fi
    else
      clear
    fi
    ;;
  clear) clear ;;
  *) echo "Usage: $0 <apply INTERFACE|apply-marker|clear>" >&2; exit 1 ;;
esac
