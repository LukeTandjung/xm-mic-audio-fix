{ runCommand }:
runCommand "xm-headset-dms-plugin" { } ''
  cp --recursive ${../dms} $out
''
