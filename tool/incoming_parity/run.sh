#!/bin/sh
# Host checks for Android and iOS staging, using only synthetic files.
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
java -Xmx256m -cp "$libs/*" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  -no-stdlib -no-reflect -classpath "$stdlib" -d "$scratch" \
  "$root/android/app/src/main/kotlin/com/wang/lingfer/IncomingDocument.kt" \
  "$root/android/app/src/main/kotlin/com/wang/lingfer/LegacyOriginal.kt" \
  "$root/tool/incoming_parity/LegacyCheck.kt" \
  "$root/tool/incoming_parity/InboxCheck.kt"
java -cp "$scratch:$stdlib" com.wang.lingfer.InboxCheckKt
if command -v swiftc >/dev/null && [ "$(uname -s)" = Darwin ]; then
  swiftc "$root/ios/Runner/IncomingDocument.swift" "$root/ios/Runner/LegacyOriginal.swift" \
    "$root/tool/incoming_parity/LegacyCheck.swift" "$root/tool/incoming_parity/main.swift" -o "$scratch/swift-inbox"
  "$scratch/swift-inbox"
fi
