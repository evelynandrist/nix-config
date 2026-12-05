---
name: rice-vm
description: Work on nixpad's look (Hyprland, waybar, wofi, hyprlock, the tuigreet greeter, widgets) in a VM of nixpad on dellserver - start it, apply a change in seconds, take screenshots, show it live. Use whenever changing how nixpad looks or anything in home-manager/nixpad that draws on screen, and before handing such a change to Evelyn.
---

# Working on nixpad's look in the VM

For sessions running as `agent` on dellserver. The agent has no access
to nixpad itself, no login and no test deploy: Evelyn's GitHub login is
on it. She deploys a finished branch there herself. Until then the VM is
where a change is seen.

The VM is nixpad's own config with a few things off
(`nixos/nixpad/rice-vm.nix` says which and why), built from the worktree
you are in. `rice-vm` with no arguments prints the help;
`home-manager/dellserver/rice-vm.sh` explains how it works.

## The loop

```sh
rice-vm start           # ~40 s: build from this worktree, boot, greeter
rice-vm login           # ~6 s
# edit home-manager/nixpad/waybar.nix
rice-vm apply waybar    # ~4 s: build ~/.config/waybar, restart waybar
rice-vm shot            # ~1 s: the whole screen at logical size
rice-vm shot 1200,0,336,40   # a region (logical px) at full density
rice-vm stop            # always when done: the VM holds 4 GB of RAM
```

Then Read the PNG the command prints. A whole-screen shot is 1536x960 on
the laptop screen; look at details through a region crop, not by taking
the whole screen bigger.

`apply` knows `waybar`, `wofi` (opens it with Evelyn's SUPER+D),
`hyprland` (hyprland.lua, reloaded live) and `hyprlock` (locks; unlock
with `rice-vm sh 'pkill -USR1 hyprlock'`). Any other name is taken as a
directory in ~/.config: it is linked in and you restart the program with
`rice-vm sh '<command>'`.

`apply hyprland` prints Hyprland's config errors with their line in
hyprland.lua, or "no config errors". A reload does not rerun what runs
once at login (the `hyprland.start` hook, `env`): for that, `rice-vm
rebuild`, which logs in again.

Use `rebuild` (~25 s plus the login) for anything outside ~/.config:
packages, fonts, the greeter, system settings, a new program.

## Screens

`rice-vm screen laptop|home|work` switches the one output live:
3840x2400 at 2.5 (the panel, default), 2560x1440 at 1.25 (home),
1920x1200 at 1 (work). Shots follow. The setting survives `apply
hyprland` and `rebuild`. The greeter is always on the panel's size.

## Showing Evelyn

`rice-vm view` prints a noVNC address that opens in T3's preview tab
(`preview_open`), keyboard and mouse included, and the ssh tunnel line
for her own browser or VNC viewer. QEMU's VNC stops at 2160 rows: on the
laptop screen the bottom 240 px are missing there. Screenshots are not
affected; they are taken inside the VM.

## Gotchas

- Builds see only files git knows: `git add -N` a new file before
  `start` or `apply`.
- `apply` changes only the running VM. The next `start` or `rebuild` is
  the worktree again, from a fresh disk.
- Its process names: `pkill wofi`, not `pkill -x wofi` (it runs as
  `.wofi-wrapped`); `pkill waybar` likewise.
- After login two Hyprland warnings (no hyprland-guiutils, started
  without start-hyprland) cover the top right for a few seconds. They come
  from nixpad's own config, not from the VM.
- kitty prints a missing ~/.terminal-magic/env at the top: a file that
  exists only on the laptop.
- A T3 restart stops the VM, the nightly one included. `rice-vm status`
  says whether it runs.
- There is one VM for all sessions. `status` says which worktree it was
  built from; if that is not yours, another session is using it: ask
  before stopping it.

## What only the laptop shows

Say these to Evelyn when handing over a change that touches them:

- Battery, backlight, temperature, wifi and Bluetooth devices: the VM has
  none. waybar's battery and temperature modules are hidden there, the
  network module shows ethernet.
- The OLED dimming (`oled-brightness`, gamma through hyprsunset): no
  effect in the VM.
- Monitor rules for eDP-1, DP-1 and the HP, and two screens at once: the
  VM has one output, Virtual-1, with its own rule in rice-vm.nix.
- How smooth blur and animations are: the VM renders through virgl on
  dellserver's Intel GPU, not nixpad's AMD one.
- The greeter on the real console. The VM's console has the panel's size
  and proportions; the font on amdgpu has not been compared.
- Anything that needs a secret or a login: the VM has none. Widgets that
  show such data get sample data in the VM.
