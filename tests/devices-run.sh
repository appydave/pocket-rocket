#!/bin/zsh
# Unit tests for DeviceWatch.swift (mapping, change key, calibration, debounce, write-on-change). No hardware touched.
set -e
cd "${0:A:h}/.."
T=$(mktemp -d)
cp tests/devices-test.swift "$T/main.swift"; cp DeviceWatch.swift "$T/"
swiftc "$T/main.swift" "$T/DeviceWatch.swift" -o "$T/devices-test"
"$T/devices-test"
