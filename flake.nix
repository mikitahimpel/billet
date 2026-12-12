# nix develop, nix run .#test-backend, nix run .#test-swift (Linux), nix run .#test-ios (Mac),
# nix run .#warmbuild-setup (once per Mac). Xcode stays outside Nix. The checks: scripts/checks.sh.
{
  description = "billet's development tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  # The same release as warmbuild/action in .github/workflows/ios.yml: bump both together, then run
  # `warmbuild start` again on each Mac.
  inputs.warmbuild.url = "github:warmbuild/action/v1.14.3";
  inputs.warmbuild.inputs.nixpkgs.follows = "nixpkgs";

  outputs = { nixpkgs, warmbuild, ... }:
    let
      darwinPkgs = nixpkgs.legacyPackages.aarch64-darwin;
      warmbuildCli = warmbuild.packages.aarch64-darwin.warmbuild;
      linuxPkgs = nixpkgs.legacyPackages.x86_64-linux;

      # pnpm switches itself to package.json's packageManager version.
      commonTools = pkgs: with pkgs; [
        nodejs_24
        pnpm_10
        jq
        libwebp
        # `pnpm admin` signs a person in to Cloudflare Access with it.
        cloudflared
      ];

      # Xcode 27.2's Swift. nixpkgs' Swift is years behind, so this is swift.org's Ubuntu build.
      swiftVersion = "6.4.2";
      swiftFor = pkgs: pkgs.stdenvNoCC.mkDerivation {
        pname = "swift-toolchain";
        version = swiftVersion;
        src = pkgs.fetchurl {
          url = "https://download.swift.org/swift-${swiftVersion}-release/ubuntu2404/"
            + "swift-${swiftVersion}-RELEASE/swift-${swiftVersion}-RELEASE-ubuntu24.04.tar.gz";
          sha256 = "135snd7if3sw9np0z184a49kjj9iv013l2bdkbc9sidd830bx7if";
        };
        # SwiftPM finds swiftc only through the usr/bin layout.
        installPhase = "mkdir $out && cp -r usr $out/usr";
        # Build steps start tools with an empty environment, so LD_LIBRARY_PATH can't work.
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        buildInputs = with pkgs; [
          curl
          libuuid
          libxml2_13 # libxml2.so.2; later versions are .so.16
          ncurses
          sqlite
          stdenv.cc.cc.lib
          zlib
        ];
        # Only lldb needs these, and nothing here debugs.
        autoPatchelfIgnoreMissingDeps = [ "libedit.so.2" "libpython3.12.so.1.0" ];
        dontStrip = true;
      };

      # Swift's clang looks for glibc and GCC files in /usr, so it runs in an Ubuntu-like sandbox.
      pcEnvFor = pkgs:
        let
          swift = swiftFor pkgs;
        in
        pkgs.buildFHSEnv {
          name = "pc-env";
          targetPkgs = pkgs: (commonTools pkgs) ++ (with pkgs; [
            binutils
            curl
            gcc.cc # unwrapped, so crtbeginS.o and libgcc land in /usr/lib/gcc
            git
            libxml2_13
            ncurses
            pkg-config
            sqlite
            tzdata
            util-linux
            z3
            zlib
          ]);
          extraOutputsToInstall = [ "dev" ];
          profile = ''
            export PATH="${swift}/usr/bin:$PATH"
          '';
          runScript = "bash";
        };

      linuxCheck = suite: {
        type = "app";
        program = "${linuxPkgs.writeShellScript "test-${suite}" ''
          exec ${pcEnvFor linuxPkgs}/bin/pc-env scripts/checks.sh ${suite}
        ''}";
      };
      darwinCheckTools = commonTools darwinPkgs ++ [ warmbuildCli ];
      # Run in a checkout: the checks are the checkout's own. "$@" passes nix run's arguments on.
      darwinCheck = suite: {
        type = "app";
        program = "${darwinPkgs.writeShellScript "test-${suite}" ''
          export PATH="${darwinPkgs.lib.makeBinPath darwinCheckTools}:$PATH"
          cd "$(git rev-parse --show-toplevel)"
          exec scripts/checks.sh ${suite} "$@"
        ''}";
      };
    in
    {
      apps = {
        x86_64-linux = {
          test-backend = linuxCheck "backend";
          test-swift = linuxCheck "swift";
        };
        aarch64-darwin = {
          test-backend = darwinCheck "backend";
          test-ios = darwinCheck "ios";
          warmbuild-setup = {
            type = "app";
            program = "${darwinPkgs.writeShellScript "warmbuild-setup" ''
              export PATH="${darwinPkgs.lib.makeBinPath [ warmbuildCli ]}:$PATH"
              exec ${./scripts/warmbuild-setup.sh}
            ''}";
          };
        };
      };

      devShells = {
        # NoCC keeps Xcode's clang and swift first.
        aarch64-darwin.default = darwinPkgs.mkShellNoCC {
          packages = commonTools darwinPkgs ++ [ warmbuildCli ];
        };
        x86_64-linux.default = (pcEnvFor linuxPkgs).env;
      };

      packages.x86_64-linux.pc-env = pcEnvFor linuxPkgs;
    };
}
