#!/bin/bash
set -euo pipefail

export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
cd "$(dirname "$0")"
set -a
source ./project.env
set +a

cd SwiftGen
swiftgen config run --config swiftgen.yml
