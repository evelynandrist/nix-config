# Dev servers on dellserver that have a name of their own:
# https://<name>.internal.qwt.ch, through nginx on packardserver (LAN and
# VPN only). Used in ../packardserver/nginx.nix and in agent.nix.
#
# For a front-end whose sign-in and API only accept a page under a known
# https address, so that it can be opened on a phone, where the page cannot
# be localhost. The names are registered there one by one, hence a fixed
# list: three, for three dev servers side by side.
#
# The ports are that front-end's own default and the two after it, and on
# purpose outside the range in t3-tunnel-ports.nix: any project's dev server
# may take a port in that range, and would then show up under these names.
{
  rimon = 3000;
  rimon2 = 3001;
  rimon3 = 3002;
}
