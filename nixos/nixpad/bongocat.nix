# Keyboard access for the cat in the bar (home-manager/nixpad/cat.nix), and
# for nothing else: Evelyn is not in the input group. The cat runs as
# /run/wrappers/bin/bongocat, setgid input. Its renderer gives the group up
# for good before it reads its config; only its input helper, started
# through the same wrapper (the patch in overlays/default.nix), takes it,
# and only while it opens keyboards. Key codes never leave the helper: it
# passes on which paw and when, nothing else.
#
# What this still allows: any program of Evelyn's can start the helper the
# same way and get those paw events, never keys.
{ pkgs, ... }: {
  security.wrappers.bongocat = {
    source = "${pkgs.wayland-bongocat}/bin/bongocat";
    owner = "root";
    group = "input";
    setgid = true;
  };
}
