#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

clang -fobjc-arc -Isrc src/P4WiFiTransport.m tests/main.m -framework Foundation -o /tmp/p4wifi-transport-test
/tmp/p4wifi-transport-test

clang -fobjc-arc -Isrc src/P4WiFiTransport.m src/P4WiFiInjector.m tests/injector_test.m \
  -framework Foundation -framework WebKit -o /tmp/p4wifi-injector-test
/tmp/p4wifi-injector-test
