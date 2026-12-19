{ pkgs, lib }:
pkgs.writeScriptBin "gwolves" ''
  #!${pkgs.python3}/bin/python3
  ${builtins.readFile ../gwolves.py}
''
