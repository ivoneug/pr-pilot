#!/bin/bash
set -euo pipefail

export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
cd "$(dirname "$0")/.."
swiftlint lint --quiet --no-cache
