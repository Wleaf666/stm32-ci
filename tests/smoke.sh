#!/bin/bash
set -euo pipefail

mkdir "$HOME/firmware"
cd "$HOME/firmware"
# Keep checkout metadata for build-firmware's dependency drift check.
cp -R --no-preserve=ownership /src/.git .
fixture=/src/tests/smoke.ioc

reject() {
    if check-cubemx . 2>reason || ! grep -Fq "$1" reason; then
        echo "Expected CubeMX validation to reject: $1" >&2
        exit 1
    fi
}

reject 'exactly one regular .ioc'
sed 's/^MxCube.Version=.*/MxCube.Version=6.18.1/' "$fixture" > smoke.ioc
reject 'MxCube.Version=6.19.0'
sed '/^MxCube.Version=/d' "$fixture" > smoke.ioc
reject 'MxCube.Version=6.19.0'
sed 's/^MxDb.Version=.*/MxDb.Version=DB.6.0.181/' "$fixture" > smoke.ioc
reject 'MxDb.Version=DB.6.0.190'
sed '/^MxDb.Version=/d' "$fixture" > smoke.ioc
reject 'MxDb.Version=DB.6.0.190'
sed 's/V1.13.1/V1.13.0/' "$fixture" > smoke.ioc
reject 'ProjectManager.FirmwarePackage='
cp "$fixture" smoke.ioc
echo 'MxCube.Version=6.19.0' >> smoke.ioc
reject 'MxCube.Version=6.19.0'
sed 's/$/\r/' "$fixture" > smoke.ioc
check-cubemx .

cp "$fixture" smoke.ioc
cpkg init --ioc smoke.ioc
build-firmware
test -s build/Debug/smoke.elf
