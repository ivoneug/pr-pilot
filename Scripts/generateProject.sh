#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
set -a
source ./project.env
set +a

export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
mkdir -p "../$PROJECT_NAME/Resources/Generated"
(cd SwiftGen && swiftgen config run --config swiftgen.yml)
bash ./xcodegen.sh

mkdir -p "../$PROJECT_NAME.xcodeproj/xcshareddata"
cp templates/IDETemplateMacros.plist "../$PROJECT_NAME.xcodeproj/xcshareddata/IDETemplateMacros.plist"
