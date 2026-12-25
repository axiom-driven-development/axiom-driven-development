#!/bin/sh
# Tests the launcher of the plugin. Usage: tests/launcher.sh [<built axioms binary>]
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
launcher="$root/plugins/axiom-driven-dev/bin/axioms"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

check() { # <name> <expected> <actual>
    if [ "$2" = "$3" ]; then
        echo "ok   $1"
    else
        echo "FAIL $1"
        echo "     expected: $2"
        echo "     actual:   $3"
        failures=$((failures + 1))
    fi
}
contains() { case "$2" in *"$1"*) echo yes ;; *) echo no ;; esac; }
fake() { # <folder> <version>
    mkdir -p "$1"
    printf '#!/bin/sh\n[ "$1" = --version ] && { echo "axioms %s"; exit 0; }\necho "ran %s [$*] ${AXIOMS_LAUNCHER:-clean}"\nexit 7\n' "$2" "$2" > "$1/axioms"
    chmod +x "$1/axioms"
}
launch() { # <PATH before the system folders> <arguments ...>
    path=$1
    shift
    output=$(HOME="$work/home" PATH="$path:/usr/bin:/bin" "$launcher" "$@" 2>&1)
    status=$?
}

version=$(sed -n 's/^expected=//p' "$launcher")
json_version() { sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$1"; }
check "the launcher names a version" yes "$([ -n "$version" ] && echo yes)"
check "the plugin manifest has the launcher's version" "$version" \
    "$(json_version "$root/plugins/axiom-driven-dev/.claude-plugin/plugin.json")"
check "the marketplace has the launcher's version" "$version" \
    "$(json_version "$root/.claude-plugin/marketplace.json")"
check "the tool has the launcher's version" "$version" \
    "$(sed -n 's/.*axiomsVersion = "\([^"]*\)".*/\1/p' "$root/tools/axioms/Sources/AxiomsCore/Version.swift")"

# spectra-scenario: axiom-setup / The binary is missing
launch "$work/none" check
check "without a binary it exits 2" 2 "$status"
check "without a binary it says how to build one" yes "$(contains 'swift build -c release' "$output")"
check "without a binary it names the version" yes "$(contains "$version" "$output")"
check "it creates nothing" "" "$(ls -A "$work")"

fake "$work/old" 0.0.1
launch "$work/old" check
check "another version is not run" 2 "$status"
check "another version is named" yes "$(contains 0.0.1 "$output")"

fake "$work/new" "$version"
launch "$work/old:$work/new" check --dir "a b"
check "the expected version is found behind another one" 7 "$status"
check "arguments are passed on, and the guard is not" "ran $version [check --dir a b] clean" "$output"

fake "$work/home/.local/bin" "$version"
launch "$work/none" build
check "the user's .local/bin is searched though it is not on PATH" 7 "$status"
rm -rf "$work/home"

launch "$(dirname "$launcher")" check
check "it does not run itself" 2 "$status"
mkdir -p "$work/copy"
cp "$launcher" "$work/copy/axioms"
launch "$work/copy:$(dirname "$launcher")" check
check "it does not run a copy of itself in a circle" 2 "$status"

if [ $# -gt 0 ]; then
    mkdir -p "$work/built" "$work/repository/.git"
    ln -s "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")" "$work/built/axioms"
    tools=$(dirname "$(command -v pandoc)")
    cd "$work/repository" || exit 1
    launch "$work/built:$tools" init
    check "the built tool creates a set through the launcher" "0 " "$status $output"
    launch "$work/built:$tools" check
    check "the built tool checks it" "0 " "$status $output"
    launch "$work/built:$tools" fly
    check "the built tool refuses a wrong command" 2 "$status"
fi

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
