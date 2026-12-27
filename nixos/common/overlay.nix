# The WireGuard overlay: one private network over all machines of the
# homelab, with Evelyn's nixpad, phone and iPad in it.
#
# Not imported by default: nixserver is outside. The members are in
# machines.nix, who talks to whom is in overlay-peers.nix, the Mac's side is
# darwin/nixbook/overlay.nix.
#
# Why: inside the home network an address is only a claim, any device can
# answer for another one's. In the overlay an address belongs to a key, so a
# firewall rule by address holds.
#
# The private key is in secrets/overlay/<host>.yaml, which only this host and
# Evelyn can read (secrets.yaml is readable for every host, the public one
# included). overlay-keys.sh makes the keys.
#
# The servers know each other by fixed LAN addresses, so the overlay comes up
# after a power cut without DNS or the internet.
#
# Status:  sudo wg show overlay
{ config, lib, pkgs, ... }:
let
  cfg = config.overlay;
  name = config.networking.hostName;
  net = import ./overlay-peers.nix { inherit lib name; };
  addressOf = member: net.members.${member}.overlay;
  isHub = name == net.hub;
  lan = "192.168.1.0/24";
  # the members that may reach everything
  trusted = lib.mapAttrsToList (_: m: m.overlay)
    (lib.filterAttrs (_: m: m.everything or false) net.members);
  each = lib.flip lib.concatMapStrings;

  # Rules outside nixos-fw stay when the firewall restarts, so they are in
  # chains of their own, emptied and hooked in again every time.
  unhook = ''
    iptables -D FORWARD -i overlay -j overlay-forward 2>/dev/null || true
    iptables -D FORWARD -o overlay -j overlay-forward 2>/dev/null || true
    iptables -t nat -D PREROUTING -i overlay -j overlay-pre 2>/dev/null || true
    iptables -t nat -D POSTROUTING -j overlay-post 2>/dev/null || true
  '';
in {
  options.overlay = {
    accept = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.port);
      default = { };
      example = { packardserver = [ 30041 ]; };
      description = "TCP ports this host opens for a member, over the overlay only.";
    };
    forward = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf (lib.types.submodule {
        options = {
          to = lib.mkOption { type = lib.types.str; };
          ports = lib.mkOption { type = lib.types.listOf lib.types.port; };
        };
      }));
      default = { };
      description = ''
        Only on the hub: what the members that travel may reach on the other
        machines (TCP), unless machines.nix gives them everything. What they
        reach on the hub itself is its own firewall's.
      '';
    };
  };

  config = {
    assertions = [{
      assertion = cfg.forward == { } || isHub;
      message = "overlay.forward only works on ${net.hub}.";
    }];

    sops.secrets."overlay/private_key" = {
      sopsFile = ../../secrets/overlay/${name}.yaml;
      key = "private_key";
      restartUnits = [ "wireguard-overlay.service" ];
    };

    networking.wireguard.interfaces.overlay = {
      ips = [ "${net.address}/24" ];
      listenPort = lib.mkIf (!net.isRoaming) net.port;
      privateKeyFile = config.sops.secrets."overlay/private_key".path;
      peers = map (peer: peer // {
        # the home address changes, and on nixpad there may be no network yet
        dynamicEndpointRefreshSeconds = if net.isRoaming then 60 else 0;
      }) net.peers;
    };
    networking.networkmanager.unmanaged = [ "interface-name:overlay" ];

    environment.systemPackages = [ pkgs.wireguard-tools ];

    boot.kernel.sysctl = lib.mkIf isHub { "net.ipv4.ip_forward" = lib.mkDefault 1; };

    networking.firewall = {
      allowedUDPPorts = lib.mkIf (!net.isRoaming) [ net.port ];

      extraCommands = ''
        # An overlay address that does not come out of the tunnel is forged.
        iptables -I nixos-fw -s ${net.range} ! -i overlay -j DROP
        iptables -I nixos-fw -i lo -j nixos-fw-accept
      '' + lib.concatStrings (lib.mapAttrsToList (member: lib.concatMapStrings (port: ''
        iptables -A nixos-fw -i overlay -p tcp -s ${addressOf member} --dport ${toString port} -j nixos-fw-accept
      '')) cfg.accept)
      # The hub passes on what is listed and nothing else, neither from the
      # home network into the overlay nor the other way.
      + lib.optionalString isHub (unhook + ''
        iptables -N overlay-forward 2>/dev/null || iptables -F overlay-forward
        iptables -t nat -N overlay-pre 2>/dev/null || iptables -t nat -F overlay-pre
        iptables -t nat -N overlay-post 2>/dev/null || iptables -t nat -F overlay-post
        iptables -A overlay-forward -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
        iptables -A overlay-forward -i overlay -o overlay -p icmp -j ACCEPT
      '' + lib.concatStrings (lib.mapAttrsToList (member: lib.concatMapStrings (rule: ''
        iptables -A overlay-forward -i overlay -o overlay -p tcp -s ${addressOf member} -d ${addressOf rule.to} -m multiport --dports ${lib.concatMapStringsSep "," toString rule.ports} -j ACCEPT
      '')) cfg.forward)
      # The home network answers to this host, it knows no overlay addresses.
      + each trusted (address: ''
        iptables -A overlay-forward -i overlay -o overlay -s ${address} -j ACCEPT
        iptables -A overlay-forward -i overlay -s ${address} -d ${lan} -j ACCEPT
        iptables -t nat -A overlay-pre -s ${address} -d ${net.lanRange} -j NETMAP --to ${lan}
        iptables -t nat -A overlay-post -s ${address} -d ${lan} -j MASQUERADE
      '') + ''
        iptables -A overlay-forward -j DROP
        iptables -I FORWARD -i overlay -j overlay-forward
        iptables -I FORWARD -o overlay -j overlay-forward
        iptables -t nat -I PREROUTING -i overlay -j overlay-pre
        iptables -t nat -I POSTROUTING -j overlay-post
      '');

      extraStopCommands = lib.mkIf isHub unhook;
    };
  };
}
