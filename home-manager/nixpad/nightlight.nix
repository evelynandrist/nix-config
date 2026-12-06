# Night light: a moon in the bar. A click turns it on for tonight: wlsunset
# warms the screen as far as the sun has set over Switzerland, so late in
# the evening it is warm at once, and cools it again at sunrise. It does
# not come back by itself the next evening: a timer stops it late in the
# morning, and it does not start at login.
#
# wlsunset and not hyprsunset's temperature: wlsunset works out sunset and
# sunrise itself and fades. It changes the gamma ramp, hyprsunset the
# colour matrix, so the OLED dimming (oled-brightness in hyprland.nix)
# works alongside it, as it did when wlsunset was run by hand.
{ lib, pkgs, ... }:
let
  # The middle of Switzerland; a few minutes off at the borders.
  latitude = "46.8";
  longitude = "8.2";
  signal = 6;
  refreshBar = "${pkgs.procps}/bin/pkill -RTMIN+${toString signal} waybar";

  nightlight = pkgs.writeShellApplication {
    name = "nightlight";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      case "''${1:-toggle}" in
        toggle)
          if systemctl --user is-active -q nightlight; then
            systemctl --user stop nightlight
          else
            systemctl --user start nightlight
          fi ;;
        waybar)
          if systemctl --user is-active -q nightlight; then
            echo '{"alt":"on","class":"on","tooltip":"Night light on until sunrise"}'
          else
            echo '{"alt":"off","class":"off","tooltip":"Night light off"}'
          fi ;;
        *) echo "usage: nightlight [toggle | waybar]" >&2; exit 1 ;;
      esac
    '';
  };
in {
  home.packages = [ nightlight ];

  systemd.user.services.nightlight = {
    Unit = {
      Description = "Night light (wlsunset)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${lib.getExe pkgs.wlsunset} -l ${latitude} -L ${longitude} -t 4000 -T 6500";
      ExecStartPost = refreshBar;
      ExecStopPost = refreshBar;
    };
    # No Install: only the bar starts it.
  };

  # Well after sunrise all year (sunrise is at 8:15 at the latest), so
  # stopping it changes nothing on screen, only the moon in the bar.
  systemd.user.timers.nightlight-off = {
    Unit.Description = "Night light off for the day";
    Timer = {
      OnCalendar = "*-*-* 10:00";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
  systemd.user.services.nightlight-off = {
    Unit.Description = "Night light off for the day";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.systemd}/bin/systemctl --user stop nightlight";
    };
  };

  programs.waybar.settings.mainBar."custom/nightlight" = {
    exec = "nightlight waybar";
    return-type = "json";
    interval = "once";
    inherit signal;
    format = "{icon}";
    format-icons = { on = "󰖔"; off = "󰖔"; };
    on-click = "nightlight toggle";
  };
}
