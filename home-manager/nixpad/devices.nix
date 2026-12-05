# USB drives, Wi-Fi, Bluetooth and the AirPods.
#
# Wi-Fi and Bluetooth are TUIs in a floating kitty, on a key and on a click
# in the bar (waybar.nix uses keymap.apps.wifi and .bluetooth). nmtui and not
# impala: impala only talks to iwd, and nixpad runs NetworkManager.
#
# There is no notification daemon yet, so udiskie and airpods-connect say
# nothing for now; the AirPods play their own sound when they connect.
{ config, lib, pkgs, ... }:
let
  exec = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd})";
  floating = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd}, { float = true })";
  # color-sequences.sh gives the terminal the theme's palette.
  tui = cmd: "kitty sh -c '$HOME/.config/color-sequences.sh; exec ${cmd}'";

  # Taking the AirPods over from the phone often fails the first few times;
  # retrying is all it takes. Found by name so no address is in this repo.
  airpods-connect = pkgs.writeShellApplication {
    name = "airpods-connect";
    runtimeInputs = [ pkgs.bluez pkgs.gnugrep pkgs.coreutils ];
    text = ''
      mac=$(bluetoothctl devices Paired | grep -i airpods | head -n1 | cut -d' ' -f2)
      if [ -z "$mac" ]; then
        echo "no paired AirPods" >&2
        exit 1
      fi
      for _ in 1 2 3 4 5; do
        bluetoothctl connect "$mac" && exit 0
        sleep 2
      done
      exit 1
    '';
  };
in {
  home.packages = [ airpods-connect pkgs.librepods ];

  keymap.apps = {
    wifi = tui "nmtui";
    bluetooth = tui "bluetuith";
  };

  keymap.binds = [
    { mods = [ "mod" ]; key = "W"; raw.hyprland = floating config.keymap.apps.wifi; }
    { mods = [ "mod" ]; key = "B"; raw.hyprland = floating config.keymap.apps.bluetooth; }
    { mods = [ "mod" "shift" ]; key = "B"; raw.hyprland = exec "airpods-connect"; }
  ];

  # Mounts USB drives as they come in, under /run/media/<user>/<label>; the
  # tray icon (only while a drive is in) unmounts them. Needs udisks2,
  # nixos/nixpad/configuration.nix.
  services.udiskie = {
    enable = true;
    automount = true;
    tray = "auto";
    settings.device_config = [
      # rimonssd mounts through its own fstab entry (configuration.nix).
      { id_uuid = "CA47-0649"; ignore = true; }
    ];
  };

  # An experiment: LibrePods (noise control, ear detection, battery in the
  # tray) and, with the Apple vendor ID in configuration.nix, the AirPods on
  # the phone and nixpad at the same time. Drop both if that does not work.
  systemd.user.services.librepods = {
    Unit = {
      Description = "LibrePods (AirPods)";
      After = [ "graphical-session.target" "tray.target" ];
      PartOf = [ "graphical-session.target" ];
      Requires = [ "tray.target" ];
    };
    Service = {
      ExecStart = "${lib.getExe pkgs.librepods} --hide";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
