# The host sets its own LAN address (machines.nix), on any cable: the
# built-in port and a USB adapter alike. An adapter has its own MAC address,
# so a reservation in the router would not follow the host to it.
#
# Not imported by default: the servers import this file.
#
# The router still has a reservation (Static DHCP) for each of them. It
# keeps the address out of the router's pool, no matter which MAC it names.
{ config, ... }:
let
  address = (import ./machines.nix).machines.${config.networking.hostName}.lan;
in {
  networking.networkmanager.enable = true;
  # Otherwise NetworkManager makes up a DHCP connection for a cable it has no
  # profile for yet, and at its first start that is before the one below
  # exists. The host then stays on whatever address the router gives it.
  networking.networkmanager.settings.main.no-auto-default = "*";
  # Cable only. A saved Wi-Fi with the same address would keep the cable from
  # connecting: NetworkManager refuses an address that something already uses.
  networking.networkmanager.unmanaged = [ "type:wifi" ];
  networking.networkmanager.ensureProfiles.profiles.cable = {
    connection = {
      id = "cable";
      type = "ethernet";
    };
    ipv4 = {
      method = "manual";
      address1 = "${address}/24,192.168.1.1";
      dns = "192.168.1.1;";
    };
    ipv6.method = "auto";
  };
}
