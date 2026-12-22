# The firmware's "performance" profile, for the laptops that work as
# servers.
#
# Not imported by default: only dellserver, precisionserver and cranium
# import this file. They are always on mains power. nixpad runs on battery
# and keeps the default.
#
# With it the CPU may draw more and the fans spin up sooner. Under full CPU
# load on the default profile, dellserver reached 99 °C with its fans at
# half speed.
#
# dellserver's alienware-wmi driver gets the step below. On a Dell G15 its
# "performance" is G-Mode, which runs the fans at full speed even when the
# machine is idle. With "balanced-performance" they stop at idle, and under
# full load they reach 4000 rpm and the CPU holds 4 GHz at 99 °C.
#
# A udev rule, not a tmpfiles one: the drivers behind the profile (dell-pc,
# alienware-wmi) can load after tmpfiles has run. The rules set every
# driver's profile; dellserver has two.
{ ... }: {
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="platform-profile", ATTR{name}!="alienware-wmi", ATTR{profile}="performance"
    ACTION=="add", SUBSYSTEM=="platform-profile", ATTR{name}=="alienware-wmi", ATTR{profile}="balanced-performance"
  '';
}
