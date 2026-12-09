#!/usr/bin/env bash
# Usage:
#   examples/ios/build_app.sh [sdk] [output-app]
#     sdk:        simulator (default) | device
#     output-app: path to the .app bundle to produce
set -eu
cd "$(dirname "$0")/../.."

DIR=examples/ios
SDK_KIND=${1:-simulator}
OUT_APP=${2:-$DIR/build/wind-ios.app}

case "$SDK_KIND" in
simulator)
	SUBTARGET=iphonesimulator
	SDK_NAME=iphonesimulator
	MINOS=17.4-simulator
	;;
device)
	SUBTARGET=iphone
	SDK_NAME=iphoneos
	MINOS=17.4
	;;
*)
	echo "build_app: unknown sdk '$SDK_KIND' (want simulator|device)" >&2
	exit 1
	;;
esac

if ! command -v xcrun >/dev/null 2>&1; then
	echo "build_app: xcrun not found; this script must run on macOS with Xcode" >&2
	echo "  (or set IPHONE_SDK_PATH to an iOS SDK and CLANG to an Apple-target clang)" >&2
	exit 1
fi

SDK_PATH=${IPHONE_SDK_PATH:-$(xcrun --sdk "$SDK_NAME" --show-sdk-path)}
CLANG=${CLANG:-$(xcrun --sdk "$SDK_NAME" --find clang)}
BUILD=$PWD/$DIR/build/obj-$SDK_KIND
rm -rf "$BUILD" "$OUT_APP"
mkdir -p "$BUILD" "$OUT_APP"

echo "==> odin objects ($SUBTARGET)"
odin build "$DIR" -target:darwin_arm64 -subtarget:"$SUBTARGET" \
	-build-mode:obj -no-entry-point -out:"$BUILD"

echo "==> link ($SDK_NAME)"
# shellcheck disable=SC2086
"$CLANG" -target arm64-apple-ios"$MINOS" -isysroot "$SDK_PATH" \
	"$BUILD"/*.o ${WIND_IOS_EXTRA_LIBS:-} \
	-framework UIKit -framework Foundation -framework QuartzCore \
	-framework CoreGraphics -framework Metal -framework OpenGLES \
	-o "$OUT_APP/wind-ios"

cp "$DIR/Info.plist" "$OUT_APP/Info.plist"
printf 'APPL????' >"$OUT_APP/PkgInfo"
chmod +x "$OUT_APP/wind-ios"

echo "==> codesign"
if [ "$SDK_KIND" = simulator ]; then
	codesign --force --sign - "$OUT_APP"
else
	codesign --force --sign "${CODESIGN_IDENTITY:--}" "$OUT_APP"
fi

echo "==> $OUT_APP"
file "$OUT_APP/wind-ios"
