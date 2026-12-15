#!/bin/bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_root="${AER_BUILD_DIR:-"$project_dir/.build"}"
mkdir -p "$build_root/Tests" "$build_root/ModuleCache"
build_root="$(cd "$build_root" && pwd)"
cd "$project_dir"

run_suite() {
    local executable="$build_root/Tests/$1"
    shift
    xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$build_root/ModuleCache" \
        App/Rules/*.swift "$@" -o "$executable"
    "$executable"
}

run_suite reminder-rules-tests Tests/ReminderRulesTests.swift
run_suite preview-fixtures-tests -D DEBUG App/Debug/PreviewFixtures.swift Tests/PreviewFixturesTests.swift
