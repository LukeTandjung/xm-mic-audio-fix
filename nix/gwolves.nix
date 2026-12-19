{ pkgs, lib }:
pkgs.rustPlatform.buildRustPackage {
  pname = "gwolves";
  version = "0.1.0";

  src = lib.cleanSourceWith {
    src = ../gwolves;
    filter = path: type: baseNameOf path != "target";
  };
  cargoLock.lockFile = ../gwolves/Cargo.lock;

  meta = {
    description = "G-Wolves XVI:0 HID configuration CLI";
    license = lib.licenses.mit;
    mainProgram = "gwolves";
    platforms = lib.platforms.linux;
  };
}
