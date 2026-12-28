#!/usr/bin/env bash
## Behavioural check: the prune script of DistroImageSync names checkouts under the workspace's source/
## folder, whatever tier the caller's context holds, and never a folder of the built cache.
rigSource="$( cd "$( dirname "$0" )/../../.." && pwd -P )" || exit 1
: "${MMDAPP:?⛔ ERROR: MMDAPP is not set}"
mkdir -p "$MMDAPP/.local/temp" && rigRoot="$( mktemp -d "$MMDAPP/.local/temp/SyncOrphanSourceCheck.XXXXXX" )" || exit 1
rigRoot="$( cd "$rigRoot" && pwd -P )" || exit 1
trap 'rm -rf -- "$rigRoot"' EXIT

export MDLT_ORIGIN="$rigSource" MMDAPP="$rigRoot"
mkdir -p "$rigRoot/source/rig/one/.git" "$rigRoot/.local/source-cache/sources/rig/one"

rigFail=0
rigAssert(){
	if [ "$2" = "$3" ] ; then echo "ok   $1" ; else echo "FAIL $1: got $2, want $3" ; rigFail=1 ; fi
}

rigSync(){
	(
		. "$rigSource/myx/myx.distro-system/sh-scripts/DistroImageSync.fn.sh" > /dev/null 2>&1 || exit 1
		git(){ ## the rig's checkout is a folder with a .git folder, and its one possible change is a file named uncommitted
			[ ! -e "$2/uncommitted" ] || echo '?? uncommitted'
		}
		Distro(){
			case "$1" in
				ListDistroProjects) echo rig/one ;;
			esac
		}
		## the caller stands on a built tier, as a bare run does in a workspace that has one
		MDSC_SOURCE="$rigRoot/.local/source-cache/sources"
		DistroImageSync "$@" 2> /dev/null
		echo "caller: $MDSC_SOURCE"
	)
}

rigAssert "the prune script names the clean checkout under source/, and leaves the caller's tier as it was" \
	"$( rigSync --script-prune-orphaned-projects | tr '\n' '|' )" "rm -rf $rigRoot/source/rig/one|caller: $rigRoot/.local/source-cache/sources|"
: > "$rigRoot/source/rig/one/uncommitted"
rigAssert "a checkout with uncommitted work is skipped, by its source path" "$( rigSync --script-prune-orphaned-projects | sed -n 1p )" "# skip (dirty): $rigRoot/source/rig/one"
rm -rf "$rigRoot/source/rig/one/.git"
rigAssert "a folder that is no checkout is skipped, by its source path" "$( rigSync --script-prune-orphaned-projects | sed -n 1p )" "# skip (no-git): $rigRoot/source/rig/one"

[ "$rigFail" = 0 ] || exit 1
echo "SYNC_ORPHAN_SOURCE: OK"
