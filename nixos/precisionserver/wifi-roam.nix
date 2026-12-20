# Switch to a clearly stronger saved Wi-Fi, as phones do.
#
# NetworkManager only roams between access points with the same network
# name. At home there are two names (the router and the access point in
# Evelyn's room) and the laptop gets moved between rooms, so it would stay
# on the far one as long as that still holds. Every 5 minutes this compares
# the saved networks in range and switches when one is at least 20 points
# stronger (NetworkManager's 0-100 signal), so similar networks don't make
# it flip back and forth. A switch drops the connection for a few seconds.
#
# Does nothing while a cable is up: Wi-Fi is off then
# (../common/wifi-fallback.nix).
{ config, pkgs, ... }:
{
  systemd.services.wifi-roam = {
    description = "Switch to a clearly stronger saved Wi-Fi";
    after = [ "NetworkManager.service" ];
    startAt = "*:0/5";
    serviceConfig.Type = "oneshot";
    path = [ config.networking.networkmanager.package ];
    script = ''
      margin=20

      # nmcli -g separates fields with ':' and writes a ':' inside a field as '\:'
      last() { printf '%s' "''${1##*:}"; }
      rest() { local r=''${1%:*}; printf '%s' "''${r//\\:/:}"; }

      active=""
      while IFS= read -r line; do
        if [ "$(last "$line")" = 802-11-wireless ]; then active=$(rest "$line"); break; fi
      done < <(nmcli -g NAME,TYPE connection show --active 2>/dev/null || true)
      [ -n "$active" ] || exit 0

      # strongest signal per network name in range
      declare -A signal
      while IFS= read -r line; do
        s=$(last "$line"); ssid=$(rest "$line")
        [ -n "$ssid" ] && [ "$s" -gt "''${signal[$ssid]:-0}" ] && signal[$ssid]=$s
      done < <(nmcli -g SSID,SIGNAL device wifi list --rescan yes 2>/dev/null || true)

      ssidOf() { nmcli -g 802-11-wireless.ssid connection show "$1" 2>/dev/null || true; }
      current=''${signal[$(ssidOf "$active")]:-0}

      best=""; bestSignal=$(( current + margin - 1 ))
      while IFS= read -r line; do
        [ "$(last "$line")" = 802-11-wireless ] || continue
        name=$(rest "$line")
        [ "$name" = "$active" ] && continue
        s=''${signal[$(ssidOf "$name")]:-0}
        if [ "$s" -gt "$bestSignal" ]; then best=$name; bestSignal=$s; fi
      done < <(nmcli -g NAME,TYPE connection show 2>/dev/null || true)

      if [ -n "$best" ]; then
        echo "switching from $active ($current) to $best ($bestSignal)"
        nmcli connection up "$best" || nmcli connection up "$active" || true
      fi
    '';
  };
}
