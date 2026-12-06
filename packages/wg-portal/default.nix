{ stdenv, fetchurl, autoPatchelfHook, lib }:
stdenv.mkDerivation (finalAttrs: {
  pname = "wg-portal";
  version = "2.3.1";
  src = fetchurl {
    url = "https://github.com/h44z/wg-portal/releases/download/v${finalAttrs.version}/wg-portal_linux_amd64";
    hash = "sha256-9zmffXvYQWlQnA+ls4Jmh6AcKE8NOlrQh3vdb0PxTlE=";
  };
  dontUnpack = true;
  nativeBuildInputs = [ autoPatchelfHook ];
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/wg-portal"
    runHook postInstall
  '';
  meta = {
    description = "WireGuard configuration portal";
    homepage = "https://wgportal.org/";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "wg-portal";
  };
})
