#!/bin/sh
# xcodebuild, except when agent-device starts its XCTest runner on a real
# iPhone or iPad. xcodebuild copies the runner to the device on every start,
# and iOS then wants to check the developer certificate online before it
# launches the copy. The dock app puts the iPad on the camera's Wi-Fi, which
# has no internet, so a runner started there never came up. After one start
# that installed the runner, later starts tell xcodebuild to launch the copy
# that is on the device (UseDestinationArtifacts), which needs no check.
real=/usr/bin/xcodebuild

xctestrun= destination= testing= prev=
for arg in "$@"; do
  case "$prev" in
    -xctestrun) xctestrun=$arg ;;
    -destination) destination=$arg ;;
  esac
  [ "$arg" = test-without-building ] && testing=1
  prev=$arg
done

case "$testing:$xctestrun:$destination" in
  1:*/apple-runner/derived/ios-device/*/Build/Products/*.xctestrun:platform=iOS,id=*) ;;
  *) exec "$real" "$@" ;;
esac

udid=${destination##*id=}
udid=${udid%%,*}
root=${xctestrun%%/derived/ios-device/*}
build=${xctestrun#"$root"/derived/ios-device/}
build=${build%%/*}
# Names the build whose runner is on this device. Another build of the
# runner, a new agent-device for example, is installed the usual way.
marker=$root/installed-$udid
runner=com.callstack.agentdevice.runner.uitests.xctrunner

installed() {
  xcrun devicectl device info apps --device "$udid" 2>/dev/null | grep -q "$runner"
}

if [ "$(cat "$marker" 2>/dev/null)" = "$build" ] && installed; then
  # Keeps the original path in its name: agent-device finds the process to
  # stop by that path.
  copy=$xctestrun.installed.xctestrun
  target=TestConfigurations.0.TestTargets.0
  if cp "$xctestrun" "$copy" &&
    plutil -replace "$target.UseDestinationArtifacts" -bool YES "$copy" &&
    plutil -replace "$target.UITargetAppBundleIdentifier" -string com.callstack.agentdevice.runner "$copy" &&
    plutil -replace "$target.TestBundleDestinationRelativePath" -string PlugIns/AgentDeviceRunnerUITests.xctest "$copy"
  then
    for key in TestHostPath UITargetAppPath DependentProductPaths TestBundlePath; do
      plutil -remove "$target.$key" "$copy" 2>/dev/null
    done
    plutil -remove CodeCoverageBuildableInfos "$copy" 2>/dev/null
    # agent-device deletes its own file at the end, not this one.
    find "${xctestrun%/*}" -name '*.installed.xctestrun' -mmin +5 ! -path "$copy" -delete 2>/dev/null
    i=0
    for arg in "$@"; do
      i=$((i + 1))
      [ "$arg" = "$xctestrun" ] && arg=$copy
      set -- "$@" "$arg"
    done
    shift "$i"
    exec "$real" "$@"
  fi
fi

# The usual start, which installs the runner. A runner that is up a minute
# later was installed and passed the certificate check.
rm -f "$marker"
(
  sleep 60
  kill -0 $$ 2>/dev/null &&
    xcrun devicectl device info processes --device "$udid" 2>/dev/null | grep -q AgentDeviceRunnerUITests-Runner &&
    printf '%s\n' "$build" >"$marker"
) </dev/null >/dev/null 2>&1 &
exec "$real" "$@"
