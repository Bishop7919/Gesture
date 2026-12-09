#!/bin/bash
# Builds Gesture-<version>.zip from the current commit and publishes a GitHub release.
#
# Usage:
#   ./release.sh v0.2.0 --title "Gesture 0.2.0" --notes "What changed" [--prerelease] [--dry-run]
#
# --dry-run builds and checks the zip but does not publish anything.

cd "$(dirname "$0")" || exit 1

fail() { echo "Release stopped: $*" >&2; exit 1; }

usage() {
	echo "Usage: ./release.sh <version> [--title \"Title\"] [--notes \"Notes\"] [--prerelease] [--dry-run]"
	echo "Example: ./release.sh v0.2.0 --title \"Gesture 0.2.0\" --notes \"Adds X\" --prerelease"
	exit 1
}

# --- Arguments --------------------------------------------------------------
version="" title="" notes="" has_title=0 has_notes=0 prerelease=0 dry_run=0
while [ $# -gt 0 ]; do
	case "$1" in
		--title)      [ $# -ge 2 ] || usage; title="$2"; has_title=1; shift 2 ;;
		--notes)      [ $# -ge 2 ] || usage; notes="$2"; has_notes=1; shift 2 ;;
		--prerelease) prerelease=1; shift ;;
		--dry-run)    dry_run=1; shift ;;
		-h|--help)    usage ;;
		-*)           echo "Unknown option: $1"; usage ;;
		*)            [ -z "$version" ] || usage; version="$1"; shift ;;
	esac
done
[ -n "$version" ] || usage

number="${version#v}"                     # v0.1.0 -> 0.1.0
echo "$number" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.]+)?$' \
	|| fail "\"$version\" isn't a version like v0.1.0"
tag="v$number"
zip="Gesture-$number.zip"

# --- Safety checks ----------------------------------------------------------
# Both clients' manifests: Forever (Camelot) and Retail.
TOCS=(Gesture_Camelot.toc Gesture.toc)

# Files a .toc lists, one per line, in order.
toc_files() {
	grep -vE '^[[:space:]]*(#|$)' "$1" | tr -d '\r' | tr '\\' '/' \
		| sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'
}

for toc in "${TOCS[@]}"; do
	[ -f "$toc" ] || fail "$toc is missing."
	toc_version=$(grep -E '^## Version:' "$toc" | sed -E 's/^## Version:[[:space:]]*//' | tr -d '\r')
	[ "$toc_version" = "$number" ] \
		|| fail "$toc says version $toc_version, but you asked for $number. Update ## Version in both .toc files first."
done

[ "$(toc_files "${TOCS[0]}")" = "$(toc_files "${TOCS[1]}")" ] \
	|| fail "${TOCS[0]} and ${TOCS[1]} don't list the same files in the same order."

if [ -n "$(git status --porcelain)" ]; then
	if [ "$dry_run" -eq 1 ]; then
		echo "Note: uncommitted changes are not included; the zip is built from the last commit."
	else
		fail "there are uncommitted changes. Commit them first (the zip is built from the last commit)."
	fi
fi

if [ "$dry_run" -eq 0 ]; then
	command -v gh >/dev/null 2>&1 || fail "the GitHub CLI (gh) isn't installed: brew install gh"
	gh auth status >/dev/null 2>&1 || fail "gh isn't logged in: run gh auth login"
	[ -n "$(git branch -r --contains HEAD 2>/dev/null)" ] \
		|| fail "the current commit isn't on GitHub yet. Push it first."
	git rev-parse -q --verify "refs/tags/$tag" >/dev/null && fail "tag $tag already exists."
fi

echo "== Running checks =="
./run-tests.sh > /dev/null 2>&1 || fail "./run-tests.sh did not pass. Run it to see the problems."
echo "All checks passed"

# --- Build the zip ----------------------------------------------------------
echo "== Building $zip =="
rm -f "$zip"
git archive --format=zip --prefix=Gesture/ -o "$zip" HEAD || fail "couldn't build the zip."

# Expected: Gesture/, both .toc files, icon.tga, Bindings.xml (loaded by name,
# not listed in the .toc) and every file the .toc files list.
expected=$(mktemp)
actual=$(mktemp)
trap 'rm -f "$expected" "$actual"' EXIT
{
	echo "Gesture/"
	for toc in "${TOCS[@]}"; do
		echo "Gesture/$toc"
		toc_files "$toc" | sed 's|^|Gesture/|'
	done
	echo "Gesture/icon.tga"
	echo "Gesture/Bindings.xml"
} | sort -u > "$expected"
unzip -Z1 "$zip" | sort -u > "$actual"

extra=$(comm -13 "$expected" "$actual" | grep -v '/$')    # ignore folder entries
missing=$(comm -23 "$expected" "$actual")

if [ -n "$extra" ] || [ -n "$missing" ]; then
	rm -f "$zip"
	echo "The zip was wrong, so it has been deleted." >&2
	if [ -n "$extra" ]; then
		echo "Files that shouldn't be in it (add them to .gitattributes with export-ignore):" >&2
		echo "$extra" | sed 's/^/  /' >&2
	fi
	if [ -n "$missing" ]; then
		echo "Files missing from it (are they committed?):" >&2
		echo "$missing" | sed 's/^/  /' >&2
	fi
	exit 1
fi

echo "Contents:"
sed 's/^/  /' "$actual"

if [ "$dry_run" -eq 1 ]; then
	echo
	echo "Dry run: $zip built and checked; nothing was published."
	exit 0
fi

# --- Publish ----------------------------------------------------------------
echo "== Publishing $tag =="
args=("$tag" "$zip" --target "$(git rev-parse HEAD)")
[ "$has_title" -eq 1 ] && args+=(--title "$title")
[ "$has_notes" -eq 1 ] && args+=(--notes "$notes")
[ "$prerelease" -eq 1 ] && args+=(--prerelease)

gh release create "${args[@]}" || fail "gh release create failed (the zip is kept: $zip)."
git fetch --tags --quiet 2>/dev/null
echo
echo "Released $tag with $zip"
