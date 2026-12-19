#!/usr/bin/env bash
set -euo pipefail

destination=${1:?Specify a source checkout directory}
pr=$(gh api repos/openwrt/openwrt/pulls/27637 --jq '[.state, .head.sha] | @tsv')
read -r state patch_head <<< "$pr"

if [[ $state != open ]]; then
	echo "OpenWrt PR #27637 is $state; skipping the fork build."
	echo "build=false" >> "$GITHUB_OUTPUT"
	exit 0
fi

git clone --filter=blob:none --no-checkout --single-branch --branch main \
	https://github.com/openwrt/openwrt.git "$destination"
cd "$destination"
upstream_head=$(git rev-parse refs/remotes/origin/main)
git fetch --no-tags origin refs/pull/27637/head
if [[ $(git rev-parse FETCH_HEAD) != "$patch_head" ]]; then
	echo "PR #27637 changed while fetching. Retry the workflow." >&2
	exit 1
fi

patch_base=$(git merge-base "$upstream_head" "$patch_head")
git checkout --detach "$patch_head"
git -c user.name='github-actions[bot]' \
	-c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
	-c commit.gpgsign=false \
	rebase --onto "$upstream_head" "$patch_base"

{
	echo "upstream=$upstream_head"
	echo "patch=$patch_head"
	echo "source=$(git rev-parse HEAD)"
	echo "build=true"
} >> "$GITHUB_OUTPUT"
