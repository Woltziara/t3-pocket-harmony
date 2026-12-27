#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
D="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="$D/sdk" HOS_SDK_HOME="$D/sdk" JAVA_HOME="$D/jbr/Contents/Home"
export PATH="$JAVA_HOME/bin:$D/tools/node/bin:$D/tools/ohpm/bin:$D/tools/hvigor/bin:$PATH"
ohpm install
hvigorw assembleHap -p product=default -p buildMode=debug --no-daemon
