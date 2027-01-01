#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
work=.local/qa
mkdir -p "$work"
for f in AppScope build-profile.json5 hvigor hvigorfile.ts oh-package.json5 entry scripts; do
  rsync -a --exclude build --exclude oh_modules "$f" "$work/"
done
cd "$work"
sed -i '' 's/t3pocket/t3pocketqa/' AppScope/app.json5
sed -i '' 's/T3 Pocket/T3 测试/' AppScope/resources/base/element/string.json
sed -i '' "s@s.origin + path@'http://127.0.0.1:45820' + path@;s@'wss://' + s.origin.slice(8)@'ws://127.0.0.1:45820'@;s@s.origin + link.relativeUrl@'http://127.0.0.1:45820' + link.relativeUrl@" entry/src/main/ets/Studio.ets
scripts/build.sh >../qa.log 2>&1
target="${POCKET_QA_TARGET:-127.0.0.1:5555}"
case "$target" in
  127.0.0.1:5555|127.0.0.1:15555) ;;
  *) printf '%s\n' 'Use the dedicated loopback HarmonyOS simulator.' >&2; exit 2 ;;
esac
h=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
"$h" -t "$target" install -r entry/build/default/outputs/default/entry-default-unsigned.hap
"$h" -t "$target" shell aa start -a EntryAbility -b com.oscarwoltz.t3pocketqa
