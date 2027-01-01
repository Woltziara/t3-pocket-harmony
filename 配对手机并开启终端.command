#!/bin/bash
set -eu
cd "$(dirname "$0")"
exec /usr/bin/swift scripts/Pair.swift --terminal "$@"
