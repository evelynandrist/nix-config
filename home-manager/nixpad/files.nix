# Files and videos from the keyboard: yazi in the terminal ($mod+E, or `y`
# in a shell, which leaves the shell in the folder yazi was in), mpv for
# videos.
{ pkgs, ... }: {
  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    shellWrapperName = "y";
  };

  # autoload: opening one video queues the rest of its folder, so > and <
  # step through them, also when opened from yazi.
  programs.mpv = {
    enable = true;
    scripts = [ pkgs.mpvScripts.autoload ];
  };
}
