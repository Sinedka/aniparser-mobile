{
  description = "AniParser Mobile - Flutter + Android SDK/NDK development shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      # Android toolchain and emulator are developed/tested primarily on Linux.
      supportedSystems = [ "x86_64-linux" ];
      forEachSystem = f: nixpkgs.lib.genAttrs supportedSystems f;
    in
    {
      devShells = forEachSystem (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config = {
              allowUnfree = true;
              android_sdk.accept_license = true;
            };
          };
          # Keep these in sync with android/app/build.gradle.kts after Flutter create.
          buildToolsVersion = "36.0.0";
          androidComposition = pkgs.androidenv.composeAndroidPackages {
            platformVersions = [ "35" "36" ];
            buildToolsVersions = [ "35.0.0" buildToolsVersion ];
            includeNDK = true;
            ndkVersions = [ "30.0.16248370" ];
            cmakeVersions = [ "4.1.2" ];
            # No emulator images in the default dev shell; create an AVD separately.
            includeSystemImages = false;
          };
          sdkRoot = "${androidComposition.androidsdk}/libexec/android-sdk";
        in
        {
          emulator = pkgs.mkShell {
            packages = [ (pkgs.androidenv.emulateApp {
              name = "aniparser-emulator";
              deviceName = "AniParser";
              platformVersion = "35";
              abiVersion = "x86_64";
              systemImageType = "google_apis";
              androidEmulatorFlags = "-no-window -no-audio -no-snapshot -gpu swiftshader_indirect -memory 2048";
            }) ];
          };
          default = pkgs.mkShell {
            packages = with pkgs; [
              flutter
              jdk17
              git
              gh
              openssh
              androidComposition.androidsdk
              libcpr
              nlohmann_json
              curl.bin
              curl.dev
              vcpkg
              perl
              zip
              unzip
              cmake
              gnumake
              ninja
              pkg-config
              patch
              xz
              nixfmt
            ];

            ANDROID_HOME = sdkRoot;
            # Older Gradle and native tooling sometimes still use this deprecated alias.
            ANDROID_SDK_ROOT = sdkRoot;
            JAVA_HOME = pkgs.jdk17.home;
            GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/${buildToolsVersion}/aapt2";

            shellHook = ''
              # NDK layout varies across pinned nixpkgs (ndk/<version> or ndk-bundle).
              for candidate in "$ANDROID_HOME"/ndk/* "$ANDROID_HOME"/ndk-bundle; do
                if [ -d "$candidate" ]; then
                  export ANDROID_NDK_ROOT="$candidate"
                  break
                fi
              done
              export PATH="$ANDROID_HOME/platform-tools:$PATH"
              export PATH="$HOME/.pub-cache/bin:$PATH"
              echo "AniParser Mobile | Flutter + Android SDK/NDK | $(git --version)"
              echo "SDK: $ANDROID_HOME"
              echo "NDK: ''${ANDROID_NDK_ROOT:-not detected}"
              echo "Check: flutter doctor -v ; adb devices -l ; gh auth status"
              echo "Note: nixpkgs and SDK versions become pinned when you commit flake.lock."
            '';
          };
        });
    };
}
