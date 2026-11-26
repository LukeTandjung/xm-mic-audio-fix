{
  lib,
  stdenvNoCC,
  makeWrapper,
  bash,
  bluez,
  coreutils,
  gawk,
  gnugrep,
  procps,
  pulseaudio,
  python3,
  systemd,
}:
stdenvNoCC.mkDerivation {
  pname = "xm-headset";
  version = "2.2";

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    install -Dm755 ${../xm.sh} $out/libexec/xm.sh
    makeWrapper $out/libexec/xm.sh $out/bin/xm \
      --prefix PATH : ${lib.makeBinPath [
        bash
        bluez
        coreutils
        gawk
        gnugrep
        procps
        pulseaudio
        python3
        systemd
      ]}

    runHook postInstall
  '';

  meta = {
    description = "Manual A2DP/HFP switching and recovery for Bluetooth headsets";
    license = lib.licenses.mit;
    mainProgram = "xm";
    platforms = lib.platforms.linux;
  };
}
