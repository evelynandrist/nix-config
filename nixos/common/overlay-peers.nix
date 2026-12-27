# Who a member of the overlay talks to, worked out from machines.nix. Used by
# overlay.nix on NixOS and darwin/nixbook/overlay.nix on the Mac.
#
# At home every machine talks to every other directly. The ones that travel
# know only cranium, which passes their traffic on. The public keys are in
# overlay-keys.json, written by overlay-keys.sh.
{ lib, name }:
let
  inherit (import ./machines.nix) machines overlay;
  inherit (overlay) hub range lanRange port;
  keys = lib.importJSON ./overlay-keys.json;

  members = lib.filterAttrs (_: m: m ? overlay) machines;
  roaming = lib.filterAttrs (_: m: !(m ? lan)) members;
  atHome = lib.filterAttrs (_: m: m ? lan) members;
  addresses = lib.mapAttrsToList (_: m: "${m.overlay}/32");

  toHub = {
    name = hub;
    publicKey = keys.${hub};
    allowedIPs = [ range ] ++ lib.optional (members.${name}.everything or false) lanRange;
    endpoint = "${overlay.entry}:${toString port}";
  };
  peer = other: m: {
    name = other;
    publicKey = keys.${other};
    allowedIPs = addresses ({ ${other} = m; }
      // lib.optionalAttrs (other == hub) roaming);
    # The others have no known address and open the tunnel themselves.
    endpoint = if m.server or false then "${m.lan}:${toString port}" else null;
  };
in {
  inherit hub range lanRange port members;
  address = members.${name}.overlay;
  isRoaming = roaming ? ${name};
  peers =
    if roaming ? ${name} then [ toHub ]
    else lib.mapAttrsToList peer
      (removeAttrs (atHome // lib.optionalAttrs (name == hub) roaming) [ name ]);
}
