#!/bin/sh
set -eu

scripts_dir="$(CDPATH= cd "$(dirname "$0")" && pwd)"
root="$(CDPATH= cd "$scripts_dir/.." && pwd)"
harness="$root/tools/agent-harness"
taugram_patch="$scripts_dir/dictator-taugram.patch"

usage() {
    cat >&2 <<EOF
usage: scripts/taugram-dictator-patch.sh export|apply|check

  export  write the Taugram changes in tools/agent-harness to
          scripts/dictator-taugram.patch
  apply   apply scripts/dictator-taugram.patch; when it no longer applies
          after a submodule update, merge it three-way and leave conflict markers
  check   fail when the patch file is out of date or the submodule pointer is
          not an upstream commit; run it before every commit
EOF
    exit 2
}

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

harness_git() {
    git -C "$harness" "$@"
}

require_submodule() {
    [ -f "$harness/Package.swift" ] ||
        die "Initialize the submodule first: git submodule update --init --recursive -- tools/agent-harness"
}

copy_index() {
    cp "$(harness_git rev-parse --path-format=absolute --git-path index)" "$1"
}

base_tree() {
    harness_git rev-parse HEAD^{tree}
}

work_tree() {
    copy_index "$tmp/work.index"
    GIT_INDEX_FILE="$tmp/work.index" harness_git add -A
    GIT_INDEX_FILE="$tmp/work.index" harness_git write-tree
}

write_patch() {
    require_submodule
    base="$(base_tree)"
    work="$(work_tree)"
    harness_git diff --binary --full-index --ignore-submodules=all "$base" "$work" > "$1"
    if grep -qE '^\+(<<<<<<<|>>>>>>>)( |$)' "$1"; then
        die "Conflict markers are still in tools/agent-harness; resolve them before exporting."
    fi
}

print_summary() {
    if [ -s "$1" ]; then
        harness_git apply --stat "$1"
    else
        echo "no Taugram changes in tools/agent-harness"
    fi
}

export_patch() {
    write_patch "$tmp/taugram.patch"
    cp "$tmp/taugram.patch" "$taugram_patch"
    print_summary "$taugram_patch"
    echo "wrote scripts/dictator-taugram.patch"
}

check_pointer() {
    require_submodule
    head="$(harness_git rev-parse HEAD)"
    staged="$(git -C "$root" ls-files -s tools/agent-harness | awk '{ print $2 }')"
    [ "$head" = "$staged" ] ||
        die "tools/agent-harness is at $head but the superproject records $staged. Stage the submodule bump together with the refreshed patch."
    [ -n "$(harness_git for-each-ref --contains HEAD --count=1 refs/remotes refs/tags)" ] ||
        die "tools/agent-harness is at $head, which no upstream branch or tag contains. Never commit inside the submodule: keep Taugram's Dictator changes in scripts/dictator-taugram.patch."
}

check_patch() {
    check_pointer
    write_patch "$tmp/current.patch"
    [ -f "$taugram_patch" ] && cmp -s "$tmp/current.patch" "$taugram_patch" ||
        die "scripts/dictator-taugram.patch does not match tools/agent-harness. Run sh scripts/taugram-dictator-patch.sh export and stage the patch."
    echo "scripts/dictator-taugram.patch is up to date"
}

apply_patches() {
    require_submodule
    if [ ! -s "$taugram_patch" ]; then
        echo "scripts/dictator-taugram.patch is empty, nothing to apply"
        return
    fi
    if harness_git apply --reverse --check "$taugram_patch" 2>/dev/null; then
        echo "scripts/dictator-taugram.patch is already applied"
        return
    fi
    if harness_git apply --whitespace=nowarn "$taugram_patch" 2>/dev/null; then
        echo "applied scripts/dictator-taugram.patch"
        return
    fi
    copy_index "$tmp/merge.index"
    GIT_INDEX_FILE="$tmp/merge.index" harness_git add -A
    if GIT_INDEX_FILE="$tmp/merge.index" harness_git apply --3way --whitespace=nowarn "$taugram_patch"; then
        echo "merged scripts/dictator-taugram.patch three-way; build, then run sh scripts/taugram-dictator-patch.sh export"
        return
    fi
    conflicts="$(GIT_INDEX_FILE="$tmp/merge.index" harness_git diff --name-only --diff-filter=U)"
    [ -n "$conflicts" ] ||
        die "The patch could not be merged: the blobs it was made from are not in this clone. Apply it with git -C tools/agent-harness apply --reject ../../scripts/dictator-taugram.patch and fix the .rej hunks by hand."
    printf 'Resolve the conflict markers in tools/agent-harness:\n%s\nthen run sh scripts/taugram-dictator-patch.sh export\n' "$conflicts" >&2
    exit 1
}

case "${1:-}" in
    export) export_patch ;;
    apply) apply_patches ;;
    check) check_patch ;;
    *) usage ;;
esac
