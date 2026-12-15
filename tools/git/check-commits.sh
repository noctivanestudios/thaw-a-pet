#!/usr/bin/env bash
# Commit policy (owner rule 2026-12-15, AGENTS.md "Git workflow").
# Usage: tools/git/check-commits.sh <rev-list args...>   e.g. origin/dev..HEAD
# Fails when a commit's author or committer is not the studio identity, or its message
# carries agent attribution (co-author trailers, "Generated with" lines, AI noreply addresses).
set -euo pipefail

WANT_NAME="noctivanestudios"
WANT_EMAIL="363687665+noctivanestudios@users.noreply.github.com"
ATTRIBUTION='^[[:space:]]*(co-authored-by|generated-by|assisted-by|signed-off-by):|generated with|noreply@anthropic\.com|noreply@openai\.com|🤖'

bad=0
while read -r sha; do
	[ -z "$sha" ] && continue
	ident=$(git log -1 --format='%an <%ae>|%cn <%ce>' "$sha")
	author=${ident%%|*}
	committer=${ident#*|}
	for who in "$author" "$committer"; do
		if [ "$who" != "$WANT_NAME <$WANT_EMAIL>" ]; then
			echo "commit-policy: $sha identity '$who' is not '$WANT_NAME <$WANT_EMAIL>'" >&2
			bad=1
		fi
	done
	if git log -1 --format='%B' "$sha" | grep -qiE "$ATTRIBUTION"; then
		echo "commit-policy: $sha message carries agent attribution:" >&2
		git log -1 --format='%B' "$sha" | grep -iE "$ATTRIBUTION" | sed 's/^/  /' >&2
		bad=1
	fi
done < <(git rev-list "$@")

exit $bad
