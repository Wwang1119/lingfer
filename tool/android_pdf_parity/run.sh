#!/bin/sh
# Exercise the native sizing policy with the project's Gradle distribution.
set -eu
root="$(cd "$(dirname "$0")/../.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
if [ -n "${JAVA_HOME:-}" ]; then PATH="$JAVA_HOME/bin:$PATH"; fi
version="$(sed -n 's/.*gradle-\([0-9.]*\)-.*/\1/p' "$root/android/gradle/wrapper/gradle-wrapper.properties")"
compiler="$(find "${GRADLE_USER_HOME:-$HOME/.gradle}/wrapper/dists" -path "*/gradle-$version/lib/kotlin-compiler-embeddable-*.jar" -print -quit)"
if [ -z "$compiler" ]; then echo 'Run Gradle wrapper first' >&2; exit 1; fi
libs="$(dirname "$compiler")"
stdlib="$(find "$libs" -maxdepth 1 -name 'kotlin-stdlib-[0-9]*.jar' -print -quit)"
boxVersion="$(sed -n 's/.*com\.tom-roush:pdfbox-android:\([0-9.]*\).*/\1/p' "$root/android/app/build.gradle.kts")"
boxAar="$(find "${GRADLE_USER_HOME:-$HOME/.gradle}/caches/modules-2/files-2.1/com.tom-roush/pdfbox-android/$boxVersion" -name '*.aar' -print -quit)"
if [ -z "$boxAar" ]; then echo "Build Android once before running the PDFBox checks" >&2; exit 1; fi
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$(sed -n 's/^sdk.dir=//p' "$root/android/local.properties")}}"
sdkJar="$(find "$sdk/platforms" -name android.jar -print |sort |tail -1)"
unzip -p "$boxAar" classes.jar > "$scratch/pdfbox.jar"
javac -d "$scratch" "$root"/tool/android_pdf_parity/host/*.java
classpath="$scratch:$stdlib:$scratch/pdfbox.jar:$boxAar:$sdkJar"
java -Xmx256m -cp "$libs/*" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  -no-stdlib -no-reflect -classpath "$classpath" -d "$scratch" \
  "$root/android/app/src/main/kotlin/com/wang/lingfer/PdfRenderSize.kt" \
  "$root/android/app/src/main/kotlin/com/wang/lingfer/PdfTextPages.kt" \
  "$root/android/app/src/main/kotlin/com/wang/lingfer/PdfPageLayoutExtractor.kt" \
  "$root/tool/android_pdf_parity/TextCheck.kt" \
  "$root/tool/android_pdf_parity/RenderCheck.kt"
java -cp "$classpath" com.wang.lingfer.RenderCheckKt
java -Xmx256m -cp "$classpath" com.wang.lingfer.TextCheckKt
