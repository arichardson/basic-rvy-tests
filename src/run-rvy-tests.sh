#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Fallback one-liner for running the RVY suite against a single emulator.
# The preferred way is meson directly (see the README), which registers one
# test per case and runs them in parallel; this script just drives that
# through a throwaway build directory.
#
# Usage: run-rvy-tests.sh <qemu-dir|emulator> [clang]
set -eu

SIM=$1
CC=${2:-}
SRC_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
BUILD_DIR=$(mktemp -d)
trap 'rm -rf "$BUILD_DIR"' EXIT

detect_sail_opt() {
    case "$1" in
    *0910*|*0.9.10*) echo -Dsail_0910 ;;
    *099*|*0.9.9*)   echo -Dsail_099 ;;
    *093*|*0.9.3*)   echo -Dsail_093 ;;
    *)               return 1 ;;
    esac
}

SIM_BASE=$(basename -- "$SIM")
case "$SIM_BASE" in
*qemu*)             IS_SAIL=0 ;;
*sail*|*riscv_sim*) IS_SAIL=1 ;;
*)
    case "$SIM" in
    *qemu*) IS_SAIL=0 ;;
    *sail*) IS_SAIL=1 ;;
    *)      IS_SAIL=0 ;;
    esac
    ;;
esac

if [ "$IS_SAIL" = 1 ]; then
    SAIL_OPT=$(detect_sail_opt "$SIM_BASE" || detect_sail_opt "$SIM" || :)
    if [ -z "$SAIL_OPT" ]; then
        case "$SIM" in
        *rvy*) SAIL_OPT=-Dsail_0910 ;;
        *)     SAIL_OPT=-Dsail_093 ;;
        esac
    fi
    set -- "${SAIL_OPT}=${SIM}"
else
    set -- -Dqemu="$SIM"
fi
if [ -n "$CC" ]; then
    set -- "$@" -Drvy_test_cc="$CC"
fi

meson setup "$BUILD_DIR" "$SRC_ROOT" "$@"
meson test -C "$BUILD_DIR" --print-errorlogs --suite rvy
