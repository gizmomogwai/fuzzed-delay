{
  description = "Selector UI simulator in D, laid out with a D port of Clay and drawn with raylib";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    delay = {
      url = "github:gizmomogwai/delay";
      flake = false;
    };

    # Provides the search model, matching algorithm, and optional selection memory.
    fuzzed = {
      url = "github:gizmomogwai/fuzzed";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    delay,
    fuzzed,
  }: let
    systems = ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];
    forAllSystems = function:
      nixpkgs.lib.genAttrs systems (system: function nixpkgs.legacyPackages.${system});
    # nixpkgs has only LDC 1.42.0; build 1.43.0 with nixpkgs' recipe and 1.42.0 as bootstrap compiler.
    ldc = pkgs:
      pkgs.ldc.overrideAttrs (old: {
        version = "1.43.0";
        src = pkgs.fetchFromGitHub {
          owner = "ldc-developers";
          repo = "ldc";
          tag = "v1.43.0";
          hash = "sha256-ZMYAg3WTTp09yVRSZEE+eRuVgEJSFUGHYM3u5Hfmo3o=";
          fetchSubmodules = true;
        };
        # The full LDC, druntime and Phobos test suites take far longer than the build.
        doCheck = false;
        # FindLLVM prefers versioned names like llvm-config-18, which can come from the host's /usr/bin.
        cmakeFlags = old.cmakeFlags ++ ["-DLLVM_CONFIG=${pkgs.llvm_21.dev}/bin/llvm-config"];
      });
    # nixpkgs' raylib pulls in GTK (glfw -> libdecor, for Wayland title bars) and pulseaudio.
    # The selector is a borderless X11 window without sound, so build both without them.
    raylib = pkgs:
      (
        if pkgs.stdenv.hostPlatform.isLinux
        then
          (pkgs.raylib.override {
            pulseSupport = false;
            glfw = pkgs.glfw.overrideAttrs (old: {
              # Drops the hard-coded libdecor and wayland library paths.
              postPatch = "";
              nativeBuildInputs = [pkgs.cmake pkgs.pkg-config];
              buildInputs = with pkgs; [libx11 libxrandr libxinerama libxcursor libxi libxext libxxf86vm];
              cmakeFlags = old.cmakeFlags ++ [(pkgs.lib.cmakeBool "GLFW_BUILD_WAYLAND" false)];
            });
          }).overrideAttrs {
            # Without libGLU, CMake's FindOpenGL no longer links it; raylib calls no GLU function.
            propagatedBuildInputs = [pkgs.libx11 pkgs.libxrandr];
          }
        else pkgs.raylib
      ).overrideAttrs (old: {
        # raylib saves a screenshot on F12 by default; F12 toggles Clay's debug view instead.
        cmakeFlags = old.cmakeFlags ++ [(pkgs.lib.cmakeBool "SUPPORT_SCREEN_CAPTURE" false)];
      });
  in {
    packages = forAllSystems (pkgs: rec {
      # dub-lock.json is generated with `nix run nixpkgs#dub-to-nix`.
      fuzzed-delay = pkgs.buildDubPackage {
        pname = "fuzzed-delay";
        version = self.shortRev or "dirty";
        src = self;
        dubLock = ./dub-lock.json;
        compiler = ldc pkgs;
        buildInputs = [(raylib pkgs) pkgs.stb];
        nativeBuildInputs = [pkgs.removeReferencesTo];
        # DUB can write artifacts into path dependencies, so copy the pinned sources.
        postPatch = ''
          cp --recursive ${delay} delay-src
          cp --recursive ${fuzzed} fuzzed-src
          chmod --recursive u+w delay-src fuzzed-src
          substituteInPlace dub.sdl \
            --replace-fail "../13-delay" "$PWD/delay-src"
          substituteInPlace \
            subPackages/main/dub.sdl \
            subPackages/main/dub.selections.json \
            subPackages/bookmark/dub.selections.json \
            --replace-fail "../../../14-fuzzed" "$PWD/fuzzed-src"
          substituteInPlace dub.selections.json \
            --replace-fail "../14-fuzzed" "$PWD/fuzzed-src"
        '';
        buildPhase = ''
          runHook preBuild
          for subpackage in main bookmark; do
            dub build ":$subpackage" --skip-registry=all --build=release "''${dubFlags[@]}"
          done
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir --parents "$out/bin"
          for program in fuzzed-delay fuzzed-bookmark; do
            install --mode=755 "out/main/$program/$program" "$out/bin/$program"
            # Phobos names libcurl even when unused. remove-references-to only has -t (target).
            remove-references-to -t ${pkgs.curl.out} "$out/bin/$program"
          done
          runHook postInstall
        '';
        disallowedReferences = [pkgs.curl.out];
        meta.mainProgram = "fuzzed-delay";
      };
      default = fuzzed-delay;
    });

    apps = forAllSystems (pkgs: {
      default = {
        type = "app";
        program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.fuzzed-delay}/bin/fuzzed-delay";
      };
      fuzzed-bookmark = {
        type = "app";
        program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.fuzzed-delay}/bin/fuzzed-bookmark";
      };
    });

    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [(ldc pkgs) pkgs.dub (raylib pkgs) pkgs.stb];
      };
    });
  };
}
