#!/usr/bin/env bash
set -euo pipefail

destination=${1:?Specify a source checkout directory}
pr=$(gh api repos/openwrt/openwrt/pulls/27637 --jq '[.state, .head.sha] | @tsv')
read -r state patch_head <<< "$pr"

if [[ $state != open ]]; then
	# Fail rather than skip quietly, so GitHub emails about it: a merged PR means the
	# ECW516L is in upstream snapshots and this fork build can be retired.
	echo "build=false" >> "$GITHUB_OUTPUT"
	echo "::error::OpenWrt PR #27637 is $state; no ECW516L build this week."
	exit 1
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
if ! git -c user.name='github-actions[bot]' \
	-c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
	-c commit.gpgsign=false \
	rebase --onto "$upstream_head" "$patch_base"; then
	git status --short | sed -n '/^\(UU\|AA\|DU\|UD\) /p'
	echo "::error::The ECW516L patch ($patch_head) no longer rebases onto upstream main ($upstream_head)."
	exit 1
fi

{
	echo "upstream=$upstream_head"
	echo "patch=$patch_head"
	echo "source=$(git rev-parse HEAD)"
	echo "build=true"
} >> "$GITHUB_OUTPUT"
