# Keeps the Minecraft server away from the home network and from everything
# else on this host. It is open to the internet and runs a dozen plugins that
# download themselves every night, so assume it can be taken over.
#
# Network: it answers whoever connects, and may open connections to the
# internet, but not to the home network, the VPN or this host itself, except
# for its own Geyser port. All rules go by the user `minecraft`.
#
# Files: it sees the system read-only, and of /persist only its own folder.
# /home is hidden and it has no privileges to gain (nix-minecraft sets that).
{ config, lib, ... }:
let
  dataDir = config.services.minecraft-servers.dataDir;
  router = "192.168.1.1";

  # Private, link-local, loopback, carrier-grade NAT, multicast and broadcast
  closed = [
    "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16"
    "169.254.0.0/16" "127.0.0.0/8" "100.64.0.0/10"
    "224.0.0.0/4" "240.0.0.0/4"
  ];
in {
  # In a chain of its own, so that a firewall reload can build it again.
  networking.firewall.extraCommands = ''
    for ipt in iptables ip6tables; do
      $ipt -N minecraft-out 2>/dev/null || $ipt -F minecraft-out
      $ipt -A minecraft-out -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
      $ipt -C OUTPUT -m owner --uid-owner minecraft -j minecraft-out 2>/dev/null \
        || $ipt -A OUTPUT -m owner --uid-owner minecraft -j minecraft-out
    done

    # Names: the one thing it may ask in the home network
    iptables -A minecraft-out -d ${router} -p udp --dport 53 -j RETURN
    iptables -A minecraft-out -d ${router} -p tcp --dport 53 -j RETURN
    # Itself: MCXboxBroadcast hands everyone who joins through the friends tab
    # to Geyser's signaling on loopback
    iptables -A minecraft-out -d 127.0.0.1 -p tcp --dport 19132 -j RETURN
    ${lib.concatMapStrings (range: ''
      iptables -A minecraft-out -d ${range} -j REJECT
    '') closed}
    # No IPv6 at home so far. Once there is, the other machines have public
    # addresses that no list of private ranges covers, so all of it is closed.
    ip6tables -A minecraft-out -j REJECT
  '';
  networking.firewall.extraStopCommands = ''
    for ipt in iptables ip6tables; do
      $ipt -D OUTPUT -m owner --uid-owner minecraft -j minecraft-out 2>/dev/null || true
      $ipt -F minecraft-out 2>/dev/null || true
      $ipt -X minecraft-out 2>/dev/null || true
    done
  '';

  systemd.services.minecraft-server-obstgarten = {
    # Not one moment online without the rules
    requires = [ "firewall.service" ];
    after = [ "firewall.service" ];

    serviceConfig = {
      ProtectSystem = "strict";
      TemporaryFileSystem = [ "/persist:ro" ];
      BindPaths = [ dataDir ];
      InaccessiblePaths = [
        # The nix daemon downloads things for anyone who asks, as another
        # user: a way around the network rules.
        "/nix/var/nix/daemon-socket"
        "-/run/dbus"
      ];
      NoNewPrivileges = true;

      # Its heap is never swapped out: a garbage collection walking a
      # swapped heap freezes the game for seconds.
      MemorySwapMax = 0;
    };
  };
}
