# One immutable output per wheel. Keep the application out of its dependency graph.
{ pkgs }:
let
  inherit (pkgs) lib;
  python = pkgs.python313;
  site = python.sitePackages;
  # Only use version-matched Nixpkgs packages reviewed for this interpreter.
  # Other builds may bring a second Qt stack or conflicting propagated inputs.
  native = [
    "attrs" "click" "h11" "httpx-sse" "idna" "psutil" "pycparser"
    "pyjwt" "python-dotenv" "python-multipart" "typing-extensions" "tzdata"
    "typing-inspection" "cffi"
  ];
  dependency = spec:
    let
      parts = lib.splitString "-" spec.name;
      name = lib.replaceStrings [ "_" ] [ "-" ] (lib.toLower (builtins.head parts));
      version = builtins.elemAt parts 1;
      wheel = pkgs.fetchurl spec;
    in if builtins.elem name native && python.pkgs.${name}.version == version
       then python.pkgs.${name}
       else pkgs.runCommand "python313-wheel-${name}-${version}" { } ''
         export HOME=$TMPDIR UV_NO_CACHE=1 UV_OFFLINE=1 UV_PYTHON_DOWNLOADS=never
         mkdir -p "$out/${site}"
         ln -s ${wheel} ${lib.escapeShellArg spec.name}
         ${lib.getExe pkgs.uv} pip install --offline --no-index --no-deps --no-build \
           --python ${python}/bin/python3 --target "$out/${site}" ./*.whl
         # Never retain build-time launchers or references to the input archive.
         rm -rf "$out/${site}/bin"
         rm -f "$out/${site}"/*.dist-info/direct_url.json
       '';
  environment = specs: pkgs.buildEnv {
    name = "python313-locked-dependencies";
    paths = map dependency specs;
    pathsToLink = [ "/${site}" ];
  };
  libraries = lib.makeLibraryPath (with pkgs; [
    stdenv.cc.cc.lib glib libglvnd zlib zstd fontconfig freetype libx11 libxkbcommon dbus
  ]);
  application = { name, source, subdir, module, manifest, lockHash }:
    let
      deps = environment (builtins.fromJSON (builtins.readFile manifest));
      app = pkgs.runCommand "${name}-src" { } ''
        echo "${lockHash}  ${source}/uv.lock" | sha256sum -c -
        mkdir "$out"
        cp -r ${source}/${subdir}/. "$out/"
      '';
    in pkgs.writeShellScriptBin name ''
      export LD_LIBRARY_PATH=${libraries}
      export PYTHONPATH="${app}:${deps}/${site}"
      exec ${python}/bin/python3 -sBP -m ${module} "$@"
    '';
in { inherit application dependency environment libraries site; }
