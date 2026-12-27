# Every machine and its addresses, in one place. Plain data, no module.
#
#   lan      its fixed address on the home network
#   overlay  its address in the WireGuard overlay (overlay.nix). The last
#            number is the one of the LAN address where there is one.
#   server   takes its LAN address from here (fixed-address.nix) and
#            waits for the others at that address
#   everything  reaches all of the overlay and the home network
#
# A member without `lan` travels and comes in through cranium.
{
  overlay = {
    range = "10.26.42.0/24";
    # The home network as seen through the overlay, same last number: the
    # router is 10.26.1.1. Its real addresses would clash with every other
    # network that uses 192.168.1.x, the home network included.
    lanRange = "10.26.1.0/24";
    port = 51821;
    # the way in from outside: the home address (DDNS record), where the
    # router forwards the port to the hub
    entry = "orchard.qwt.ch";
    hub = "cranium";
  };

  machines = {
    cranium = { lan = "192.168.1.56"; overlay = "10.26.42.56"; server = true; };
    dellserver = { lan = "192.168.1.57"; overlay = "10.26.42.57"; server = true; };
    precisionserver = { lan = "192.168.1.128"; overlay = "10.26.42.128"; server = true; };
    packardserver = { lan = "192.168.1.170"; overlay = "10.26.42.170"; server = true; };
    nixbook = { lan = "192.168.1.131"; overlay = "10.26.42.131"; };

    nixpad = { overlay = "10.26.42.11"; everything = true; };
    phone.overlay = "10.26.42.12";
    # Evelyn's own, not the dock's: that one belongs to the company and sits
    # behind the nixbook (darwin/nixbook/ipad-share.nix)
    ipad.overlay = "10.26.42.13";

    # the 3D printer, not a member
    anycubic.lan = "192.168.1.120";
  };
}
