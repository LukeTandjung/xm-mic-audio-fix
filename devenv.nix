{ pkgs, ... }:
{
  packages = with pkgs; [
    bash
    bluez
    cargo
    clippy
    coreutils
    dbus
    jq
    kdePackages.qtdeclarative
    kdePackages.qttools
    libnotify
    pulseaudio
    python3
    quickshell
    rustc
    rustfmt
    shellcheck
    util-linux
    wireplumber
  ];

  tasks."project:check".exec = ''
    shellcheck xm.sh tests/test-dms-controller.sh tests/test-gwolves-controller.sh tests/test-gwolves-protocol.sh
    cargo fmt --manifest-path gwolves/Cargo.toml --check
    cargo clippy --manifest-path gwolves/Cargo.toml --all-targets -- -D warnings
    nix flake check --no-build
  '';

  tasks."project:test".exec = ''
    set -euo pipefail
    export DMS_SHELL_DIR="$(nix build --no-link --print-out-paths .#dms)"
    for test_script in tests/test-*.sh; do
      case "$test_script" in
        tests/test-widget-e2e.sh|tests/test-widget-ui.sh)
          printf 'Skipping Plasma-only check: %s\n' "$test_script"
          ;;
        *)
          bash "$test_script"
          ;;
      esac
    done
  '';
}
