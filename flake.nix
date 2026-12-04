# The tools billet's scripts expect, at the versions the repo pins elsewhere (.node-version,
# packageManager, .xcode-version). Xcode, XcodeGen and the Simulators stay outside Nix.
#
#   nix develop                    Node, pnpm, Python, jq, cwebp; on Linux also Swift
#   nix run .#test-backend         the backend checks (scripts/checks.sh), Mac and Linux
#   nix run .#test-swift           the Swift package checks that build on Linux
#   nix run .#pc-env -- -c <cmd>   Linux: the tools for one command
{
  description = "billet's development tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { nixpkgs, ... }:
    let
      darwinPkgs = nixpkgs.legacyPackages.aarch64-darwin;
      linuxPkgs = nixpkgs.legacyPackages.x86_64-linux;

      # pnpm 10 switches itself to the exact version in package.json's packageManager, so any
      # pnpm 10 from nixpkgs runs 10.30.3.
      commonTools = pkgs: with pkgs; [
        nodejs_24 # .node-version
        pnpm_10
        python3 # apps/ios/scripts/testflight tests
        jq
        libwebp # cwebp, for docs/images
      ];

      # The Swift of Xcode 27.2 (.xcode-version). nixpkgs' Swift lags years behind, so this is
      # swift.org's Ubuntu 24.04 build, with its library paths patched for Nix.
      swiftVersion = "6.4.2";
      swiftFor = pkgs: pkgs.stdenvNoCC.mkDerivation {
        pname = "swift-toolchain";
        version = swiftVersion;
        src = pkgs.fetchurl {
          url = "https://download.swift.org/swift-${swiftVersion}-release/ubuntu2404/"
            + "swift-${swiftVersion}-RELEASE/swift-${swiftVersion}-RELEASE-ubuntu24.04.tar.gz";
          sha256 = "135snd7if3sw9np0z184a49kjj9iv013l2bdkbc9sidd830bx7if";
        };
        # SwiftPM finds swiftc through the usr/bin layout, so the folder keeps it.
        installPhase = "mkdir $out && cp -r usr $out/usr";
        # Each binary records where its libraries are. Some build steps start tools with an empty
        # environment, and Nix's loader ignores the sandbox's /etc/ld.so.cache, so neither
        # LD_LIBRARY_PATH nor the sandbox's /usr/lib would reach them.
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        buildInputs = with pkgs; [
          curl
          libuuid
          libxml2_13 # libxml2.so.2, Ubuntu 24.04's; 2.14 and later are libxml2.so.16
          ncurses
          sqlite
          stdenv.cc.cc.lib
          zlib
        ];
        # Only the debugger (lldb) wants these: Ubuntu's libedit soname, and the Python it embeds.
        # pc-test never debugs, so lldb stays broken rather than pulling in Python 3.12.
        autoPatchelfIgnoreMissingDeps = [ "libedit.so.2" "libpython3.12.so.1.0" ];
        dontStrip = true;
      };

      # A bubblewrap sandbox laid out like Ubuntu, holding the libraries swift.org lists for
      # Ubuntu 24.04. The rest of the file system ($HOME, /tmp, /dev/shm) is the host's.
      pcEnvFor = pkgs:
        let
          swift = swiftFor pkgs;
        in
        pkgs.buildFHSEnv {
          name = "pc-env";
          targetPkgs = pkgs: (commonTools pkgs) ++ (with pkgs; [
            binutils
            curl
            # Unwrapped: clang looks for crtbeginS.o and libgcc in /usr/lib/gcc/<triple>/<version>.
            gcc.cc
            git
            libxml2_13
            ncurses
            pkg-config
            sqlite
            tzdata
            util-linux # flock, for pc-test's queue
            z3
            zlib
          ]);
          extraOutputsToInstall = [ "dev" ];
          profile = ''
            export PATH="${swift}/usr/bin:$PATH"
          '';
          runScript = "bash";
        };

      # Runs one suite of scripts/checks.sh from the current directory, so it checks the working
      # tree, not the copy of the repo in the Nix store.
      linuxCheck = suite: {
        type = "app";
        program = "${linuxPkgs.writeShellScript "test-${suite}" ''
          exec ${pcEnvFor linuxPkgs}/bin/pc-env scripts/checks.sh ${suite}
        ''}";
      };
      darwinCheck = suite: {
        type = "app";
        program = "${darwinPkgs.writeShellScript "test-${suite}" ''
          export PATH="${darwinPkgs.lib.makeBinPath (commonTools darwinPkgs)}:$PATH"
          exec scripts/checks.sh ${suite}
        ''}";
      };
    in
    {
      apps = {
        x86_64-linux = {
          test-backend = linuxCheck "backend";
          test-swift = linuxCheck "swift";
        };
        # The Swift packages are checked on the Mac with Xcode: pnpm ios:test.
        aarch64-darwin.test-backend = darwinCheck "backend";
      };

      devShells = {
        # NoCC: Xcode's clang and swift must stay first on the Mac.
        aarch64-darwin.default = darwinPkgs.mkShellNoCC { packages = commonTools darwinPkgs; };
        # An interactive shell inside pc-env. Scripts use `nix run .#pc-env -- -c <command>`:
        # this shell enters the sandbox from its shellHook, so `nix develop --command` can't.
        x86_64-linux.default = (pcEnvFor linuxPkgs).env;
      };

      packages.x86_64-linux.pc-env = pcEnvFor linuxPkgs;
    };
}
