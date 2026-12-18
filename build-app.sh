#!/usr/bin/env bash
# Builds AeroSpace.app (optimized, with an app icon and a bundle id) and installs it to /Applications.
# A lighter version of build-release.sh: no man pages, no shell completion, no zip/brew cask.
#
# Requires the self-signed "aerospace-codesign-certificate" (see dev-docs/development.md).
# The stable signature lets macOS remember the Accessibility permission across rebuilds.
# Pass --codesign-identity - to sign ad-hoc instead (the permission has to be granted again after every rebuild)
cd "$(dirname "$0")"
source ./script/setup.sh

codesign_identity="aerospace-codesign-certificate"
install=1
while test $# -gt 0; do
    case $1 in
        --codesign-identity) codesign_identity="$2"; shift 2 ;;
        --no-install) install=0; shift ;;
        *) echo "Unknown option $1" > /dev/stderr; exit 1 ;;
    esac
done

if test "$codesign_identity" != "-" && ! /usr/bin/security find-identity -v -p codesigning | grep -q "\"$codesign_identity\""; then
    echo "ERROR: codesign certificate '$codesign_identity' not found. See dev-docs/development.md" > /dev/stderr
    exit 1
fi

./generate.sh

build_info_file="$PWD/.build-info.txt"
printf '%s\n%s\n%s\n' "0.0.0-SNAPSHOT" "$(git rev-parse HEAD)" "$(git rev-parse --short HEAD)" > "$build_info_file"

rm -rf .release && mkdir .release
./script/build-release-app.sh --build-info-file "$build_info_file" --codesign-identity "$codesign_identity"
./script/build-release-cli.sh --build-info-file "$build_info_file" --codesign-identity "$codesign_identity"

if test $install == 1; then
    /usr/bin/osascript -e 'quit app "AeroSpace"' 2> /dev/null || true
    rm -rf /Applications/AeroSpace.app
    cp -r .release/AeroSpace.app /Applications/AeroSpace.app
    echo
    echo "Installed /Applications/AeroSpace.app"
    echo "The 'aerospace' CLI is in $PWD/.release/aerospace"
else
    echo
    echo "$PWD/.release/AeroSpace.app"
fi
