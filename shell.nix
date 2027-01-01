# Dev shell for this repo: the SDK that global.json pins, plus the tools the
# git hooks drive (husky runs dotnet tasks, commitlint runs through npx).
# Enter with `nix-shell`.
#
# The 11 SDK comes from a nixpkgs revision pinned here, not from the machine's
# channel: the channel differs between machines and its dotnet-sdk_11 may not
# carry the version global.json pins, which would turn every build into
# sdk-not-found.
#
# The net10 runtime comes from the machine's channel instead. The pinned
# revision's 10.0.16 and 11.0.1 runtimes demand a newer glibc than some dev
# machines ship, while the channel's bundled runtime is built for the local
# system; the husky, csharpier and test-host processes are all net10 and bind
# to it.
{ pkgs ? import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/2996381a2e5e795cb45c4fa0d24255d4684a71f1.tar.gz";
    sha256 = "0nmgwc78yfwaan9y5acix62hgddij369hwlmhxg597xrf68ic065";
  }) { }
, channelPkgs ? import <nixpkgs> { } }:

let
  # A DOTNET_ROOT holding the pinned 11 SDK beside the channel's net10
  # runtime, so SDK resolution honours global.json while net10 processes find
  # a runtime their glibc can load. The SDK version directory is recreated
  # with symlinked contents rather than linked whole: MSBuild hands the
  # selected SDK root to the test host as DOTNET_ROOT, so that root - not the
  # store path behind a symlink - is where the runtime lookup happens.
  dotnetRoot = pkgs.runCommand "dotnet-root" { } ''
    mkdir -p "$out/sdk" "$out/shared/Microsoft.NETCore.App" "$out/host/fxr"
    # The muxer roots at its own binary and ignores DOTNET_ROOT, so the
    # copy here is what makes the farm the root for every child process.
    cp ${pkgs.dotnet-sdk_11}/bin/dotnet "$out/dotnet"
    # docfx's BuildHost locates MSBuild through the sdk tree and rejects
    # symlinked sdk contents, so the sdk directories are copied whole.
    for sdk in ${pkgs.dotnet-sdk_11}/share/dotnet/sdk/*; do
      cp -rL "$sdk" "$out/sdk/$(basename "$sdk")"
    done
    # The runtime docfx's BuildHost runs on has no matching sdk directory,
    # so alias every bundled runtime version to the sdk directory. A future
    # nixpkgs could ship several sdk versions; alias to the highest.
    sv="$(basename "$(ls -d "$out/sdk"/* | sort -V | tail -1)")"
    for rv in ${pkgs.dotnet-sdk_11}/share/dotnet/shared/Microsoft.NETCore.App/*; do
      ln -sfn "$out/sdk/$sv" "$out/sdk/$(basename "$rv")"
    done
    for rt in ${pkgs.dotnet-sdk_11}/share/dotnet/shared/Microsoft.NETCore.App/* \
              ${channelPkgs.dotnet-sdk_10}/share/dotnet/shared/Microsoft.NETCore.App/*; do
      ln -sfn "$rt" "$out/shared/Microsoft.NETCore.App/$(basename "$rt")"
    done
    mkdir -p "$out/shared/Microsoft.AspNetCore.App"
    for rt in ${pkgs.dotnet-sdk_11}/share/dotnet/shared/Microsoft.AspNetCore.App/* \
              ${channelPkgs.dotnet-sdk_10}/share/dotnet/shared/Microsoft.AspNetCore.App/*; do
      ln -sfn "$rt" "$out/shared/Microsoft.AspNetCore.App/$(basename "$rt")"
    done
    for fx in ${channelPkgs.dotnet-sdk_10}/share/dotnet/host/fxr/* \
              ${pkgs.dotnet-sdk_11}/share/dotnet/host/fxr/*; do
      ln -sfn "$fx" "$out/host/fxr/$(basename "$fx")"
    done
    # Tests that shell out to dotnet (Augur's package e2e) restore the
    # targeting pack at the version the SDK names, and with the test's
    # cleared NuGet sources a missing pack is NU1101. The 11 SDK asks for
    # net10 packs only the pinned revision's 10 SDK carries, so merge both
    # packs trees per version directory.
    mkdir -p "$out/packs"
    for packSrc in ${pkgs.dotnet-sdk_11}/share/dotnet/packs \
                   ${pkgs.dotnet-sdk_10}/share/dotnet/packs; do
      for pk in "$packSrc"/*; do
        mkdir -p "$out/packs/$(basename "$pk")"
        for ver in "$pk"/*; do
          ln -sfn "$ver" "$out/packs/$(basename "$pk")/$(basename "$ver")"
        done
      done
    done
  '';
in
pkgs.mkShell {
  packages = [
    pkgs.dotnet-sdk_11
    pkgs.nodejs
    pkgs.git
  ];

  # The hooks shell out to these on every commit, so make them present on
  # entry. npm ci only runs while node_modules is missing.
  shellHook = ''
    export DOTNET_ROOT=${dotnetRoot}
    export PATH="$DOTNET_ROOT:$PATH"
    dotnet tool restore
    # The meta-repo keeps no hooks of its own; only repos with a .husky
    # directory wire them up.
    if [ -d .husky ]; then dotnet husky install; fi
    if [ -f package.json ] && [ ! -d node_modules ]; then npm ci; fi
  '';
}