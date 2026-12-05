# Files and videos from the keyboard: yazi in the terminal ($mod+E, or `y`
# in a shell, which leaves the shell in the folder yazi was in), mpv for
# videos.
{ lib, pkgs, ... }: {
  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    shellWrapperName = "y";
    # yazi plays through xdg-open, which can pick the browser for a video.
    settings.opener.play = [
      { run = "mpv --force-window %s"; orphan = true; desc = "mpv"; for = "unix"; }
    ];
  };

  # autoload: opening one video queues the rest of its folder, so > and <
  # step through them, also when opened from yazi.
  programs.mpv = {
    enable = true;
    scripts = [ pkgs.mpvScripts.autoload ];
    scriptOpts.autoload = { images = "no"; audio = "no"; };
  };

  # Without this xdg-open gave a .mkv to Zen.
  xdg.mimeApps.defaultApplications = lib.genAttrs [
    "video/x-matroska" "video/mp4" "video/webm" "video/quicktime"
    "video/x-msvideo" "video/mpeg" "video/ogg"
  ] (_: "mpv.desktop");
}
