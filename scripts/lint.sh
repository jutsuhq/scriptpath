#!/bin/sh
# Fails on any SwiftLint finding, warnings included; thresholds live in .swiftlint.yml.
cd "$(dirname "$0")/.." && exec swiftlint lint --strict --quiet "$@"
