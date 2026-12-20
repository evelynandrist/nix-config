# Wi-Fi as the fallback for the cable, under the same address.
#
# Not imported by default: a host imports this file, uses NetworkManager,
# and gives its cable and its home Wi-Fi the same fixed address. While a
# cable is connected, Wi-Fi is off, so the address is never on two
# interfaces at once; when the cable goes away (pulled, adapter gone), Wi-Fi
# comes back on and the host stays reachable under its address.
#
# A cable that is plugged in but leads nowhere still counts as connected.
{ config, pkgs, ... }:
let
  nmcli = "${config.networking.networkmanager.package}/bin/nmcli";
in {
  networking.networkmanager.dispatcherScripts = [{
    type = "basic";
    source = pkgs.writeShellScript "wifi-fallback" ''
      # $1 interface, $2 action
      case "$2" in up|down) ;; *) exit 0 ;; esac
      if ${nmcli} -t -f TYPE,STATE device | grep -q '^ethernet:connected$'; then
        ${nmcli} radio wifi off
      else
        ${nmcli} radio wifi on
      fi
    '';
  }];
}
