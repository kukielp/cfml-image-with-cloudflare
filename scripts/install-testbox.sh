#!/usr/bin/env bash
set -euo pipefail
VERSION="5.4.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/www"
curl -fsSL -o testbox.zip "https://downloads.ortussolutions.com/ortussolutions/testbox/${VERSION}/testbox-${VERSION}.zip"
rm -rf testbox _tb_tmp
mkdir _tb_tmp && unzip -q testbox.zip -d _tb_tmp
if [ -d "_tb_tmp/testbox" ]; then mv _tb_tmp/testbox testbox; else mv _tb_tmp testbox; fi
rm -rf testbox.zip _tb_tmp
echo "TestBox ${VERSION} vendored to www/testbox"

# Install required modules that are not bundled in the standalone zip
MODULES="$ROOT/www/testbox/system/modules"
mkdir -p "$MODULES"

# globber (path-pattern matching used by TestBox runner)
echo "Installing globber module..."
curl -fsSL -o /tmp/globber.zip "https://github.com/Ortus-Solutions/globber/archive/refs/tags/v3.1.5.zip"
rm -rf /tmp/globber_tmp
mkdir /tmp/globber_tmp
unzip -q /tmp/globber.zip -d /tmp/globber_tmp
rm -rf "$MODULES/globber"
mkdir -p "$MODULES/globber"
cp -r /tmp/globber_tmp/globber-3.1.5/* "$MODULES/globber/"
rm -rf /tmp/globber.zip /tmp/globber_tmp

# cbstreams (streaming support)
echo "Installing cbstreams module..."
curl -fsSL -o /tmp/cbstreams.zip "https://downloads.ortussolutions.com/ortussolutions/coldbox-modules/cbstreams/2.2.0/cbstreams-2.2.0.zip"
rm -rf /tmp/cbstreams_tmp
mkdir /tmp/cbstreams_tmp
unzip -q /tmp/cbstreams.zip -d /tmp/cbstreams_tmp
CBSTREAMS_ROOT="$(find /tmp/cbstreams_tmp -mindepth 1 -maxdepth 1 -type d | head -1)"
rm -rf "$MODULES/cbstreams"
mkdir -p "$MODULES/cbstreams"
cp -r "$CBSTREAMS_ROOT"/. "$MODULES/cbstreams/"
rm -rf /tmp/cbstreams.zip /tmp/cbstreams_tmp

# mockdatacfc (mock data generation)
echo "Installing mockdatacfc module..."
curl -fsSL -o /tmp/mockdata.zip "https://github.com/Ortus-Solutions/MockDataCFC/archive/refs/tags/v4.0.0.zip"
rm -rf /tmp/mockdata_tmp
mkdir /tmp/mockdata_tmp
unzip -q /tmp/mockdata.zip -d /tmp/mockdata_tmp
rm -rf "$MODULES/mockdatacfc"
mkdir -p "$MODULES/mockdatacfc"
cp -r /tmp/mockdata_tmp/cbMockData-4.0.0/* "$MODULES/mockdatacfc/"
rm -rf /tmp/mockdata.zip /tmp/mockdata_tmp

echo "TestBox ${VERSION} vendored to www/testbox (with modules: globber, cbstreams, mockdatacfc)"
