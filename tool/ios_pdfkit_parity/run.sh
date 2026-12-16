#!/bin/sh
# 在 macOS 上快速回归 iOS PDFKit 取词/渲染对齐（无需模拟器）：
#   sh tool/ios_pdfkit_parity/run.sh
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
swiftc -O "$ROOT/tool/ios_pdfkit_parity/main.swift" "$ROOT/ios/Runner/PdfWordGrouper.swift" "$ROOT/ios/Runner/PdfPageGeometry.swift" -o /tmp/lingfer_pdfkit_parity
/tmp/lingfer_pdfkit_parity
