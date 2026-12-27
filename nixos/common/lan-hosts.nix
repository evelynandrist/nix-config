# Names of the machines at home. They point into the WireGuard overlay
# (overlay.nix), only the printer, which is no member, has its LAN address.
# The addresses are in machines.nix.
#
# Not imported by default: only members of the overlay import this file
# (nixserver is outside and uses public names only).
#
# The same names exist as public Cloudflare records (<name>.internal.qwt.ch,
# pointing at these private addresses). They are repeated in /etc/hosts so
# the servers find each other without Cloudflare or the internet, and nginx
# and the mounts come up after a power cut.
#
# The document scanner cannot do WireGuard and knows dellserver by name. The
# router has a DNS entry of its own for that one, with the LAN address.
#
# Naming rule: x.qwt.ch is public, x.internal.qwt.ch is overlay only.
{ lib, ... }:
let
  domain = "internal.qwt.ch";
  machines = lib.mapAttrs (_: m: m.overlay or m.lan)
    (lib.filterAttrs (_: m: m ? lan) (import ./machines.nix).machines);
  # Old names that still point at a machine. The NAS ran TrueNAS under the
  # name truenas, which things outside this repo may still use.
  aliases = {
    cranium = [ "truenas" ];
  };
in {
  networking.hosts = lib.mapAttrs' (name: address:
    lib.nameValuePair address (lib.concatMap (n: [ "${n}.${domain}" n ])
      ([ name ] ++ aliases.${name} or [ ]))
  ) machines;

  # short names for everything else under the domain (sonarr, radarr, ...)
  networking.search = [ domain ];
}
