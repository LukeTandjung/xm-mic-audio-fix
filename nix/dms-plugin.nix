{ runCommand }:
runCommand "device-settings-dms-plugin" { } ''
  cp --recursive ${../dms} $out
''
