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
