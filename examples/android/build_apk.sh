#!/usr/bin/env bash
# Usage:
#     examples/android/build_apk.sh [package-dir] [output-apk]
set -eu
cd "$(dirname "$0")/../.."

DIR=${1:-examples/android}
OUT_APK=${2:-$DIR/wind-android.apk}

SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
if [ -z "${ANDROID_NDK_HOME:-}" ]; then
	NDK=$(ls -d "$SDK"/ndk/* 2>/dev/null | sort -V | tail -1)
else
	NDK=$ANDROID_NDK_HOME
fi
BT=$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)
API_JAR=$(ls -d "$SDK"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -1)

if [ -z "${NDK:-}" ] || [ -z "$BT" ] || [ -z "$API_JAR" ]; then
	echo "build_apk: Android SDK/NDK not found under $SDK" >&2
	exit 1
fi

export ODIN_ANDROID_NDK=$NDK
TC=$NDK/toolchains/llvm/prebuilt/linux-x86_64
GLUE=$NDK/sources/android/native_app_glue/android_native_app_glue.c

BUILD=$PWD/$DIR/build
rm -rf "$BUILD"
mkdir -p "$BUILD/arm64-v8a" "$BUILD/x86_64" "$BUILD/ndkbin"

cat >"$BUILD/ndkbin/clang" <<EOF
#!/bin/sh
exec "$TC/bin/clang" --target=x86_64-linux-android24 --sysroot="$TC/sysroot" "\$@"
EOF
chmod +x "$BUILD/ndkbin/clang"

echo "==> arm64-v8a"
odin build "$DIR" -target:linux_arm64 -subtarget:android -build-mode:shared \
	-no-entry-point -out:"$BUILD/arm64-v8a/libmain.so"

echo "==> x86_64"
"$TC/bin/x86_64-linux-android24-clang" -c "$GLUE" -I"$NDK/sources/android/native_app_glue" \
	-o "$BUILD/x86_64/glue.o"
PATH="$BUILD/ndkbin:$PATH" odin build "$DIR" -target:linux_amd64 -subtarget:android \
	-build-mode:shared -no-entry-point -out:"$BUILD/x86_64/libmain.so" \
	-extra-linker-flags:"$BUILD/x86_64/glue.o -landroid -llog"

echo "==> java"
JAVA_SRC=$PWD/android/java
CLASSES=$BUILD/classes
DEX=$BUILD/dex
mkdir -p "$CLASSES" "$DEX"
if [ -d "$JAVA_SRC" ]; then
	find "$JAVA_SRC" -name '*.java' >"$BUILD/java-sources.txt"
	javac -source 8 -target 8 -Xlint:-options -classpath "$API_JAR" -d "$CLASSES" \
		@"$BUILD/java-sources.txt"
	"$BT/d8" --lib "$API_JAR" --min-api 24 --output "$DEX" \
		$(find "$CLASSES" -name '*.class')
else
	echo "build_apk: no Java sources at $JAVA_SRC" >&2
	exit 1
fi

echo "==> package"
"$BT/aapt2" link -o "$BUILD/base.apk" -I "$API_JAR" --manifest "$DIR/AndroidManifest.xml"
STAGE=$BUILD/apk
mkdir -p "$STAGE/lib/arm64-v8a" "$STAGE/lib/x86_64"
cp "$BUILD/arm64-v8a/libmain.so" "$STAGE/lib/arm64-v8a/libmain.so"
cp "$BUILD/x86_64/libmain.so" "$STAGE/lib/x86_64/libmain.so"
cp "$DEX/classes.dex" "$STAGE/classes.dex"
(cd "$STAGE" && zip -q -X "$BUILD/base.apk" lib/arm64-v8a/libmain.so lib/x86_64/libmain.so classes.dex)

KEYSTORE=${WIND_ANDROID_KEYSTORE:-${XDG_CACHE_HOME:-$HOME/.cache}/wind-android/debug.keystore}
if [ ! -f "$KEYSTORE" ]; then
	mkdir -p "$(dirname "$KEYSTORE")"
	keytool -genkeypair -keystore "$KEYSTORE" -storepass android -keypass android \
		-alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
		-dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

"$BT/zipalign" -f -p 4 "$BUILD/base.apk" "$BUILD/aligned.apk"
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android --key-pass pass:android \
	--ks-key-alias androiddebugkey --out "$OUT_APK" "$BUILD/aligned.apk"

echo "==> $OUT_APK"
"$BT/aapt2" dump badging "$OUT_APK" | sed -n '1p;/launchable-activity/p'
