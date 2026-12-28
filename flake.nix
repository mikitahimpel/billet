# nix develop, nix run .#test-backend, nix run .#test-swift (Linux), nix run .#test-ios (Mac),
# nix run .#warmbuild-setup (once per Mac), nix run .#testflight (Mac, docs/testflight-ci.md).
# Xcode stays outside Nix. The checks: scripts/checks.sh.
{
  description = "billet's development tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  # The same release as warmbuild/action in .github/workflows/ios.yml: bump both together, then run
  # `warmbuild start` again on each Mac.
  inputs.warmbuild.url = "github:warmbuild/action/v1.14.4";
  inputs.warmbuild.inputs.nixpkgs.follows = "nixpkgs";

  outputs = { nixpkgs, warmbuild, ... }:
    let
      darwinPkgs = nixpkgs.legacyPackages.aarch64-darwin;
      warmbuildCli = warmbuild.packages.aarch64-darwin.warmbuild;
      linuxPkgs = nixpkgs.legacyPackages.x86_64-linux;

      # The one Node and pnpm, on the Mac, the pc and in CI (.github/actions/nix-toolchain): the
      # nixpkgs builds at the locked revision, so `nix flake update` moves them. pnpm switches itself to
      # package.json's packageManager version. nixpkgs builds pnpm on its default Node; this one runs
      # on ours, so `engines.node` sees the Node the scripts get.
      toolchainFor = pkgs: {
        node = pkgs.nodejs_26;
        pnpm = pkgs.pnpm_10.override { nodejs-slim = pkgs.nodejs-slim_26; };
      };

      commonTools = pkgs: with pkgs; [
        (toolchainFor pkgs).node
        (toolchainFor pkgs).pnpm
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

      # The releases' own macOS builds, pinned by hash; nixpkgs builds XcodeGen from source with a
      # whole Swift toolchain. .github/scripts/install-xcodegen.sh pins the same XcodeGen.
      xcodegen = darwinPkgs.fetchzip {
        name = "xcodegen-2.46.0";
        url = "https://github.com/yonaskolb/XcodeGen/releases/download/2.46.0/xcodegen.zip";
        hash = "sha256-7NjCsInBjkOL1RqWSaWKGDJxp/gn71rmhTWG2ErHDqA=";
      };
      sentryCli = darwinPkgs.runCommand "sentry-cli-3.8.2" {
        src = darwinPkgs.fetchurl {
          url = "https://github.com/getsentry/sentry-cli/releases/download/3.8.2/"
            + "sentry-cli-Darwin-universal";
          hash = "sha256-LRsRj6RpYLpejgzKmm4Zc2aQV3ag3cWonH0Fo5CLd9s=";
        };
      } "install -D -m 755 $src $out/bin/sentry-cli";
      testflightTools = commonTools darwinPkgs ++ [ xcodegen sentryCli ];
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
          # Archives and uploads to TestFlight; testflight.yml runs the same command.
          testflight = {
            type = "app";
            program = "${darwinPkgs.writeShellScript "testflight" ''
              export PATH="${darwinPkgs.lib.makeBinPath testflightTools}:$PATH"
              cd "$(git rev-parse --show-toplevel)"
              exec apps/ios/scripts/testflight/testflight.sh "$@"
            ''}";
          };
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

      packages = {
        x86_64-linux = toolchainFor linuxPkgs // { pc-env = pcEnvFor linuxPkgs; };
        aarch64-darwin = toolchainFor darwinPkgs;
      };
    };
}
