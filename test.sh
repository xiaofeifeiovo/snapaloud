#!/bin/bash
# 编译并运行不依赖界面的测试。本机没有 Xcode，用不了 XCTest，所以是一个普通的可执行文件。
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -target arm64-apple-macosx14.0 \
    Sources/Text/*.swift Sources/OCR/*.swift Sources/Settings/{AppConfig,LegacyImport}.swift \
    Sources/Speech/{HTTPClient,SpeechSynthesizer}.swift Tests/*.swift -o build/tests
./build/tests
