# The launcher (mod+D). Its colours come from theme.nix, read each time
# wofi opens.
{ config, ... }: {
  programs.wofi = {
    enable = true;
    style = ''
@import url("file://${config.xdg.stateHome}/theme/colors.css");

#window {
    background-color: alpha(@surface, 0.5);
    margin-right: 200px;
}

#text {
    color: @on_surface;
}

#input {
    color: @on_surface_variant;
    border: 1px solid @outline_variant;
    border-radius: 10px;

    margin-left: 100px;
    margin-right: 100px;
    margin-top: 10px;
    margin-bottom: 20px;

    box-shadow: none;
    background-color: alpha(@surface, 0.9);
}

#input:focus {
    color: @on_surface;
    border: 1px solid @primary;

    margin-left: 10px;
    margin-right: 10px;
    margin-top: 10px;
    margin-bottom: 20px;

    box-shadow: none;
    background-color: alpha(@surface, 0.9);
}

#entry {
    font-family: JetBrainsMono;
    border-radius: 10px;
    margin: 5px;
    margin-right: 20px;
    margin-left: 20px;
    padding-left: 10px;
}

#entry:focus, #entry:selected {
    background: alpha(@primary, 0.5);
    border: 1px solid @primary;
}
    '';
  };
}
