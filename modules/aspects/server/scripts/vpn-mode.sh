set -euo pipefail

operation="${1:-apply}"
requested="${2:-}"
state_dir=/var/lib/pino/vpn
mode_file="$state_dir/mode"
table=pino_vpn_egress

stored_mode() {
  if [ -f "$mode_file" ]; then
    cat "$mode_file"
  else
    echo private
  fi
}

external_interface() {
  if [ -n "$external_override" ]; then
    echo "$external_override"
    return
  fi
  ip -4 route show default \
    | awk '$1 == "default" { for (i=1; i<=NF; i++) if ($i == "dev") { print $(i+1); exit } }'
}

apply_mode() {
  local mode="$1" external
  case "$mode" in
    private|egress|full)
      external="$(external_interface)"
      if [ "$mode" != private ] && [ -z "$external" ]; then
        echo "Cannot determine the default IPv4 interface; set pino.server.vpn.externalInterface." >&2
        return 1
      fi
      # Replace the rules in one nft transaction: a failed update retains
      # the previous rules, and mode changes never leave an unfiltered gap.
      nft -f - <<EOF
add table inet $table
delete table inet $table
table inet $table {
  chain input {
    type filter hook input priority -10; policy accept;
    $(if [ "$mode" = egress ]; then printf 'iifname "%s" drop' "$interface"; fi)
    $(if [ -n "$telemt_port" ] && [ "$mode" = private ]; then printf 'iifname "%s" tcp dport %s drop' "$interface" "$telemt_port"; fi)
  }
  chain forward {
    type filter hook forward priority -10; policy accept;
    $(if [ "$mode" != egress ]; then printf 'iifname "%s" oifname "%s" ip saddr %s accept' "$interface" "$interface" "$subnet"; fi)
    $(if [ "$mode" != private ]; then printf 'iifname "%s" oifname "%s" ip saddr %s accept' "$interface" "$external" "$subnet"; fi)
    $(if [ "$mode" != private ]; then printf 'iifname "%s" oifname "%s" ip daddr %s ct state established,related accept' "$external" "$interface" "$subnet"; fi)
    iifname "$interface" drop
    oifname "$interface" drop
  }
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    $(if [ "$mode" != private ]; then printf 'ip saddr %s oifname "%s" masquerade' "$subnet" "$external"; fi)
  }
}
EOF
      sysctl -w net.ipv4.ip_forward=1 >/dev/null
      ;;
    *) echo "Invalid VPN mode in $mode_file: $mode" >&2; return 1 ;;
  esac
}

cleanup_rules() {
  sysctl -w net.ipv4.ip_forward=0 >/dev/null
  nft delete table inet $table 2>/dev/null || true
}

write_mode() {
  local mode="$1" replacement
  install -d -m 0700 "$state_dir"
  replacement="$(mktemp "$state_dir/mode.XXXXXX")"
  cleanup() { rm -f "$replacement"; }
  trap cleanup EXIT INT TERM
  printf '%s\n' "$mode" > "$replacement"
  chmod 0600 "$replacement"
  mv -f "$replacement" "$mode_file"
  trap - EXIT INT TERM
}

case "$operation" in
  apply)
    mode="$(stored_mode)"
    apply_mode "$mode"
    echo "VPN mode: $mode"
    ;;
  set)
    case "$requested" in private|egress|full) ;; *) echo "Usage: $0 set <private|egress|full>" >&2; exit 1 ;; esac
    apply_mode "$requested"
    write_mode "$requested"
    echo "VPN mode: $requested"
    ;;
  status)
    mode="$(stored_mode)"
    echo "Stored mode: $mode"
    external="$(external_interface || true)"
    echo "External interface: ${external:-unavailable}"
    printf 'ip_forward: '
    sysctl -n net.ipv4.ip_forward
    nft list table inet $table 2>/dev/null || echo "NAT: disabled"
    ;;
  cleanup)
    cleanup_rules
    echo "VPN forwarding disabled"
    ;;
  *) echo "Usage: $0 <apply|set MODE|status|cleanup>" >&2; exit 1 ;;
esac
