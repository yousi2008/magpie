set -e
# 工具链路径都可以用环境变量覆盖，默认值是作者自己构建机上的路径。
# ANDROID_ROOT: 含 aapt2/zipalign 的 Debian 根目录；JDK_BIN: JDK 的 bin；BUILD_TOOLS: 含 lib/d8.jar 的 build-tools；ANDROID_JAR: android-34 的 android.jar
# BUN_SO: arm64 的 bun 可执行文件，打包为 lib/arm64-v8a/libmagpiebun.so
R=${ANDROID_ROOT:-/workspace/work/android/root}
export LD_LIBRARY_PATH=$R/usr/lib/aarch64-linux-gnu/android:$R/usr/lib/aarch64-linux-gnu:$R/usr/lib/7zip:/workspace/work/android/croot/usr/lib/aarch64-linux-gnu:$R/usr/lib
AAPT2=${AAPT2:-$R/usr/lib/android-sdk/build-tools/debian/aapt2}; ZIPALIGN=${ZIPALIGN:-$R/usr/lib/android-sdk/build-tools/debian/zipalign}
JDK=${JDK_BIN:-/workspace/work/android/jdk/bin}
BT=${BUILD_TOOLS:-/workspace/work/android/bt/android-14}
AJ=${ANDROID_JAR:-/workspace/work/android/plat/android-34/android.jar}
cd "$(dirname "$0")"
# ABI=armeabi-v7a 打包 32 位版（需要 MAGPIE_SO，不含 Bun）；默认 arm64-v8a
ABI=${ABI:-arm64-v8a}
if [ "$ABI" = armeabi-v7a ]; then
  MAGPIE_SO=${MAGPIE_SO:-lib/armeabi-v7a/libmagpie.so}
  [ -f "$MAGPIE_SO" ] || { echo "missing $MAGPIE_SO" >&2; exit 1; }
else
  BUN_SO=${BUN_SO:-/workspace/work/magpie/apk/lib/arm64-v8a/libmagpiebun.so}
  [ -f "$BUN_SO" ] || BUN_SO=lib/arm64-v8a/libmagpiebun.so
fi
rm -rf build && mkdir -p build/gen build/classes build/dex build/stage/lib/$ABI
$AAPT2 compile --dir res -o build/res.zip
$AAPT2 link -I $AJ --manifest AndroidManifest.xml -A assets --java build/gen -o build/base.apk build/res.zip --min-sdk-version 26 --target-sdk-version 28 --version-code 31 --version-name 1.4.11 --auto-add-overlay
$JDK/javac -nowarn -source 11 -target 11 -encoding UTF-8 -classpath $AJ -d build/classes $(find src build/gen -name "*.java") 2>&1 | grep -v "bootstrap\|^warning\|^1 warning" || true
ls build/classes/com/magpie/android/MainActivity.class >/dev/null
$JDK/java -cp $BT/lib/d8.jar com.android.tools.r8.D8 --release --min-api 26 --lib $AJ --output build/dex $(find build/classes -name "*.class")
cp build/base.apk build/unsigned.apk
(cd build/dex && zip -q -X ../unsigned.apk classes.dex)
if [ "$ABI" = armeabi-v7a ]; then
  cp "$MAGPIE_SO" build/stage/lib/$ABI/libmagpie.so
else
  cp "$BUN_SO" build/stage/lib/$ABI/libmagpiebun.so
fi
(cd build/stage && zip -q -X -r ../unsigned.apk lib)
$ZIPALIGN -f -p 4 build/unsigned.apk build/aligned.apk
