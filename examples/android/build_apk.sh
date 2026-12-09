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

GA=${WIND_GAME_ACTIVITY:-0}
GA_JARS=""
GA_DEX_EXTRA=""
GA_RES_ZIPS=""
if [ "$GA" = "1" ]; then
	echo "==> gameactivity deps (gradle resolve)"
	GRADLE=${GRADLE_CMD:-}
	if [ -z "$GRADLE" ]; then GRADLE=$(command -v gradle || true); fi
	if [ -z "$GRADLE" ]; then
		GRADLE=$(find "$HOME/.gradle/wrapper/dists" -path '*/bin/gradle' -type f 2>/dev/null | sort | tail -1)
	fi
	if [ -z "$GRADLE" ]; then
		GACACHE=${XDG_CACHE_HOME:-$HOME/.cache}/wind-android
		if [ ! -x "$GACACHE/gradle-9.5.1/bin/gradle" ]; then
			mkdir -p "$GACACHE"
			curl -fsSL -o "$GACACHE/gradle.zip" \
				https://services.gradle.org/distributions/gradle-9.5.1-bin.zip
			unzip -oq "$GACACHE/gradle.zip" -d "$GACACHE"
		fi
		GRADLE="$GACACHE/gradle-9.5.1/bin/gradle"
	fi
	GAPROJ=$BUILD/garesolve
	mkdir -p "$GAPROJ"
	cat >"$GAPROJ/build.gradle" <<'EOF'
plugins { id 'java' }
repositories { google(); mavenCentral() }
configurations { ga }
dependencies {
	ga 'androidx.games:games-activity:4.4.2'
	ga 'androidx.appcompat:appcompat:1.7.0'
}
task copyGa {
	doLast {
		def out = new File(projectDir, 'deps')
		out.mkdirs()
		configurations.ga.resolvedConfiguration.resolvedArtifacts.each { a ->
			def dest = new File(out, a.file.name)
			dest.bytes = a.file.bytes
		}
	}
}
EOF
	(cd "$GAPROJ" && "$GRADLE" -q copyGa --console=plain)
	GA_DEPS=$GAPROJ/deps
	GA_AAR=$(ls "$GA_DEPS"/games-activity-*.aar | head -1)
	mkdir -p "$BUILD/ga/arm64-v8a" "$BUILD/ga/x86_64" "$BUILD/ga/jars" "$BUILD/ga/res-out"
	unzip -p "$GA_AAR" prefab/modules/game-activity/libs/android.arm64-v8a/libgame-activity.a \
		> "$BUILD/ga/arm64-v8a/libgame-activity.a"
	unzip -p "$GA_AAR" prefab/modules/game-activity/libs/android.x86_64/libgame-activity.a \
		> "$BUILD/ga/x86_64/libgame-activity.a"
	# Ugh
	cat >"$BUILD/ga/glue-symbols.map" <<'EOF'
android_app_post_exec_cmd ga_android_app_post_exec_cmd
android_app_pre_exec_cmd ga_android_app_pre_exec_cmd
android_app_read_cmd ga_android_app_read_cmd
app_dummy ga_app_dummy
EOF
	for abi in arm64-v8a x86_64; do
		mkdir -p "$BUILD/ga/$abi/objs"
		(cd "$BUILD/ga/$abi/objs" && "$TC/bin/llvm-ar" x "../libgame-activity.a")
		for obj in "$BUILD/ga/$abi/objs"/*.o; do
			"$TC/bin/llvm-objcopy" --redefine-syms="$BUILD/ga/glue-symbols.map" "$obj"
		 done
	done
	GA_ARM64_OBJS=$(ls "$BUILD"/ga/arm64-v8a/objs/*.o)
	GA_X64_OBJS=$(ls "$BUILD"/ga/x86_64/objs/*.o)
	i=0
	GA_EXTRA_PACKAGES=""
	for dep in "$GA_DEPS"/*.aar; do
		i=$((i + 1))
		d=$BUILD/ga/extract-$i
		mkdir -p "$d"
		unzip -oq "$dep" 'classes.jar' -d "$d" 2>/dev/null || true
		if [ -f "$d/classes.jar" ]; then cp "$d/classes.jar" "$BUILD/ga/jars/dep-$i.jar"; fi
		if unzip -l "$dep" | grep -q ' res/'; then
			unzip -oq "$dep" 'res/*' 'AndroidManifest.xml' -d "$d"
			"$BT/aapt2" compile --dir "$d/res" -o "$BUILD/ga/res-out/res-$i.zip"
			# generate Library R classes
			pkg=""
			"$BT/aapt2" link -o "$BUILD/ga/tmp.apk" -I "$API_JAR" \
				--manifest "$d/AndroidManifest.xml" \
				"$BUILD/ga/res-out/res-$i.zip" >/dev/null 2>&1 || true
			if [ -f "$BUILD/ga/tmp.apk" ]; then
				pkg=$("$BT/aapt2" dump badging "$BUILD/ga/tmp.apk" 2>/dev/null | \
					sed -n "s/package: name='\([^']*\)'.*/\1/p" | head -1)
				rm -f "$BUILD/ga/tmp.apk"
			fi
			if [ -n "$pkg" ]; then GA_EXTRA_PACKAGES="$GA_EXTRA_PACKAGES:$pkg"; fi
		fi
	done
	GA_EXTRA_PACKAGES=$(printf '%s' "$GA_EXTRA_PACKAGES" | tr ':' '\n' | grep -v '^$' | sort -u | paste -sd: -)
	for dep in "$GA_DEPS"/*.jar; do cp "$dep" "$BUILD/ga/jars/$(basename "$dep")"; done
	# d8 rejects the duplicate kotlin-stdlib packaging variants
	rm -f "$BUILD"/ga/jars/kotlin-stdlib-jdk7-*.jar "$BUILD"/ga/jars/kotlin-stdlib-jdk8-*.jar \
		"$BUILD"/ga/jars/kotlin-stdlib-common-*.jar
	GA_JARS=$(ls "$BUILD/ga/jars"/*.jar | tr '\n' ':' | sed 's/:$//')
	GA_DEX_EXTRA=$(ls "$BUILD/ga/jars"/*.jar)
	GA_RES_ZIPS=$(ls "$BUILD/ga/res-out"/*.zip 2>/dev/null || true)
fi

echo "==> arm64-v8a"
if [ "$GA" = "1" ]; then
	mkdir -p android/game-activity
	rm -f android/game-activity/libgame-activity.a
	"$TC/bin/llvm-ar" rcsD android/game-activity/libgame-activity.a
	odin build "$DIR" -target:linux_arm64 -subtarget:android -build-mode:shared \
		-no-entry-point -define:WIND_GAME_ACTIVITY=true -out:"$BUILD/arm64-v8a/libmain.so" \
		-extra-linker-flags:"$GA_ARM64_OBJS -lc++_shared"
else
	odin build "$DIR" -target:linux_arm64 -subtarget:android -build-mode:shared \
		-no-entry-point -out:"$BUILD/arm64-v8a/libmain.so"
fi

echo "==> x86_64"
if [ "$GA" = "1" ]; then
	mkdir -p android/game-activity
	rm -f android/game-activity/libgame-activity.a
	"$TC/bin/llvm-ar" rcsD android/game-activity/libgame-activity.a
	PATH="$BUILD/ndkbin:$PATH" odin build "$DIR" -target:linux_amd64 -subtarget:android \
		-build-mode:shared -no-entry-point -define:WIND_GAME_ACTIVITY=true \
		-out:"$BUILD/x86_64/libmain.so" \
		-extra-linker-flags:"$GA_X64_OBJS -landroid -llog -lc++_shared"
else
	"$TC/bin/x86_64-linux-android24-clang" -c "$GLUE" -I"$NDK/sources/android/native_app_glue" \
		-o "$BUILD/x86_64/glue.o"
	PATH="$BUILD/ndkbin:$PATH" odin build "$DIR" -target:linux_amd64 -subtarget:android \
		-build-mode:shared -no-entry-point -out:"$BUILD/x86_64/libmain.so" \
		-extra-linker-flags:"$BUILD/x86_64/glue.o -landroid -llog"
fi

if [ "$GA" = "1" ]; then
	echo "==> resources+"
	MANIFEST="$DIR/AndroidManifest.xml"
	if [ -f "$DIR/AndroidManifest.gameactivity.xml" ]; then
		MANIFEST="$DIR/AndroidManifest.gameactivity.xml"
	fi
	mkdir -p "$BUILD/ga/rsources"
	# shellcheck disable=SC2086
	"$BT/aapt2" link -o "$BUILD/base.apk" -I "$API_JAR" --manifest "$MANIFEST" \
		--java "$BUILD/ga/rsources" --extra-packages "$GA_EXTRA_PACKAGES" $GA_RES_ZIPS
fi

echo "==> java"
JAVA_SRC=$PWD/android/java
CLASSES=$BUILD/classes
DEX=$BUILD/dex
mkdir -p "$CLASSES" "$DEX"
if [ -d "$JAVA_SRC" ]; then
	if [ "$GA" = "1" ]; then
		find "$JAVA_SRC" -name '*.java' >"$BUILD/java-sources.txt"
		find "$BUILD/ga/rsources" -name '*.java' >>"$BUILD/java-sources.txt"
		javac -source 8 -target 8 -Xlint:-options -classpath "$API_JAR:$GA_JARS" -d "$CLASSES" \
			@"$BUILD/java-sources.txt"
		# shellcheck disable=SC2086
		"$BT/d8" --lib "$API_JAR" --min-api 24 --output "$DEX" \
			$(find "$CLASSES" -name '*.class') $GA_DEX_EXTRA
	else
		find "$JAVA_SRC" -name '*.java' ! -name 'WindGameActivity.java' >"$BUILD/java-sources.txt"
		javac -source 8 -target 8 -Xlint:-options -classpath "$API_JAR" -d "$CLASSES" \
			@"$BUILD/java-sources.txt"
		"$BT/d8" --lib "$API_JAR" --min-api 24 --output "$DEX" \
			$(find "$CLASSES" -name '*.class')
	fi
else
	echo "build_apk: no Java sources at $JAVA_SRC" >&2
	exit 1
fi

echo "==> package"
MANIFEST="$DIR/AndroidManifest.xml"
if [ "$GA" = "1" ] && [ -f "$DIR/AndroidManifest.gameactivity.xml" ]; then
	MANIFEST="$DIR/AndroidManifest.gameactivity.xml"
fi
if [ "$GA" = "1" ]; then
	:
	# base.apk was already linked above (for R generation).
else
	"$BT/aapt2" link -o "$BUILD/base.apk" -I "$API_JAR" --manifest "$MANIFEST"
fi
STAGE=$BUILD/apk
mkdir -p "$STAGE/lib/arm64-v8a" "$STAGE/lib/x86_64"
cp "$BUILD/arm64-v8a/libmain.so" "$STAGE/lib/arm64-v8a/libmain.so"
cp "$BUILD/x86_64/libmain.so" "$STAGE/lib/x86_64/libmain.so"
cp "$DEX/classes.dex" "$STAGE/classes.dex"
if [ "$GA" = "1" ]; then
	cp "$TC/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" \
		"$STAGE/lib/arm64-v8a/libc++_shared.so"
	cp "$TC/sysroot/usr/lib/x86_64-linux-android/libc++_shared.so" \
		"$STAGE/lib/x86_64/libc++_shared.so"
	(cd "$STAGE" && zip -q -X "$BUILD/base.apk" lib/arm64-v8a/libmain.so \
		lib/arm64-v8a/libc++_shared.so lib/x86_64/libmain.so \
		lib/x86_64/libc++_shared.so classes.dex)
else
	(cd "$STAGE" && zip -q -X "$BUILD/base.apk" lib/arm64-v8a/libmain.so lib/x86_64/libmain.so classes.dex)
fi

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
