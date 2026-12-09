#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Kraze Tech
# Check that a pull request changing a first-party component also bumps its PKGBUILD
# version (pkgver or pkgrel), so promote.sh (vercmp > 0) moves the built package to [kriss].
# usage: tools/ci/version-check.sh BASE_REF [HEAD_REF]
set -euo pipefail

base=$1 head=${2:-HEAD}

pkg_ver() { # pkg_ver REF PKGBUILD_PATH
  local content
  content=$(git show "$1:$2" 2>/dev/null) || { echo "0-0"; return; }
  bash -c "$content"$'\necho "${epoch:+$epoch:}$pkgver-$pkgrel"'
}

declare -A why=()
while IFS= read -r f; do
  [[ -n $f ]] || continue
  case $f in
    tools/ci/*) ;;
    tools/*) why[pkgs/kriss-tools/PKGBUILD]=$f ;;
    shell/*-check | shell/*.md) ;;
    shell/*) why[pkgs/kriss-shell/PKGBUILD]=$f ;;
    welcome/test_*.py | welcome/smoke_*.py | welcome/data/refresh-games.py | welcome/*.md) ;;
    welcome/*) why[pkgs/kriss-welcome/PKGBUILD]=$f ;;
    store/test_*.py | store/smoke_*.py) ;;
    store/*) why[pkgs/kriss-store/PKGBUILD]=$f ;;
    theme/photos/erase-hands.py | theme/sounds/make-sounds) ;;
    theme/*) why[pkgs/kriss-theme/PKGBUILD]=$f ;;
    installer/*) why[pkgs/kriss-installer/PKGBUILD]=$f ;;
  esac
done < <(git diff --name-only "$base...$head")

bad=0
for pb in $(printf '%s\n' "${!why[@]}" | sort); do
  [[ -n $pb ]] || continue
  old=$(pkg_ver "$base" "$pb")
  new=$(pkg_ver "$head" "$pb")
  if (($(vercmp "$new" "$old") <= 0)); then
    echo "version-check: $pb is still $new (base $old), but ${why[$pb]} changed — bump pkgver or pkgrel so promote.yml ships it." >&2
    bad=1
  fi
done
exit "$bad"
