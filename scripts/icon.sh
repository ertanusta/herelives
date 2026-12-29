#!/bin/sh
# Redraws the app icon.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build assets
swiftc -swift-version 6 -parse-as-library Sources/Core/*.swift Sources/Scene/*.swift scripts/icon.swift -o build/icon
build/icon
