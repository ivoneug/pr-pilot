#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
set -a
source ./project.env
set +a

xcodegen --spec xcodegen/project.yml --project ../
