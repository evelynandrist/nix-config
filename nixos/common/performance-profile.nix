# The firmware's "performance" profile, for the laptops that work as
# servers.
#
# Not imported by default: only dellserver, precisionserver and cranium
# import this file. They are always on mains power. nixpad runs on battery
# and keeps the default.
#
# The profile only matters under load: the CPU may draw more and the fans
# spin up sooner. Idle draw stays the same. Under full CPU load on the
# default profile, dellserver reached 99 °C with its fans at half speed.
#
# A udev rule, not a tmpfiles one: the drivers behind the profile (dell-pc,
# alienware-wmi) can load after tmpfiles has run. The rule sets every
# driver's profile; dellserver has two.
{ ... }: {
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="platform-profile", ATTR{profile}="performance"
  '';
}
