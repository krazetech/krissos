#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Kraze Tech
# Self-check for version-check.sh against a temporary git repo.
set -euo pipefail

chk=$(realpath "$(dirname "$0")/version-check.sh")
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT

git -C "$t" init -q -b main
git -C "$t" config user.name test
git -C "$t" config user.email test@example.invalid
mkdir -p "$t/tools/ci" "$t/pkgs/kriss-tools" "$t/store" "$t/pkgs/kriss-store"
echo '#!/bin/sh' >"$t/tools/kriss"
echo 'pkgver=1.0; pkgrel=1' >"$t/pkgs/kriss-tools/PKGBUILD"
echo 'x = 1' >"$t/store/logic.py"
echo 'pkgver=0.1; pkgrel=1' >"$t/pkgs/kriss-store/PKGBUILD"
git -C "$t" add -A && git -C "$t" commit -q -m init

# Test-only / CI-only changes need no bump.
git -C "$t" checkout -q -b ok-tests
echo '# test' >"$t/tools/ci/foo-test.sh"
echo 'assert True' >"$t/store/test_store.py"
git -C "$t" add -A && git -C "$t" commit -q -m tests
(cd "$t" && "$chk" main HEAD)

# Runtime change without a PKGBUILD bump must fail.
echo '# changed' >>"$t/tools/kriss"
git -C "$t" commit -q -am unbumped
if (cd "$t" && "$chk" main HEAD 2>/dev/null); then
  echo "FAIL: unbumped tools/kriss was accepted" >&2
  exit 1
fi

# Bumping pkgrel satisfies the check.
echo 'pkgver=1.0; pkgrel=2' >"$t/pkgs/kriss-tools/PKGBUILD"
git -C "$t" commit -q -am bumped
(cd "$t" && "$chk" main HEAD)
echo "version-check: ok"
