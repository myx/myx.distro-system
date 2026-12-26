#!/usr/bin/env bash
## Behavioural check: an index that cannot be read fails ListDistroDeclares, and a task list that
## cannot be built fails DistroImageSync. A failed index call ends with set +e, so its caller tests the status.
rigSource="$( cd "$( dirname "$0" )/../../.." && pwd -P )" || exit 1
rigHere="$( cd "$( dirname "$0" )" && pwd -P )" || exit 1
rigRoot="$( mktemp -d "$rigHere/.rig-sync-status.XXXXXX" )" || exit 1
trap 'rm -rf -- "$rigRoot"' EXIT

export MDLT_ORIGIN="$rigSource" MMDAPP="$rigRoot"

rigFail=0
rigAssert(){
	if [ "$2" = "$3" ] ; then echo "ok   $1" ; else echo "FAIL $1: got $2, want $3" ; rigFail=1 ; fi
}

rigList(){
	(
		export rigListStatus="$1"
		. "$rigSource/myx/myx.distro-system/sh-scripts/ListDistroDeclares.fn.sh" > /dev/null 2>&1 || exit 1
		DistroSystemContext(){ set +e ; return "$rigListStatus" ; }
		if ( ListDistroDeclares --all-filter-and-cut rig-filter ) > /dev/null 2>&1 ; then echo passed ; else echo failed ; fi
	)
}
rigAssert "an unreadable declares index fails the listing" "$( rigList 1 )" failed
rigAssert "while a readable one passes" "$( rigList 0 )" passed

rigSync(){
	(
		export rigListStatus="$1"
		shift
		. "$rigSource/myx/myx.distro-system/sh-scripts/DistroImageSync.fn.sh" > /dev/null 2>&1 || exit 1
		Distro(){ set +e ; return "$rigListStatus" ; }
		if ( DistroImageSync "$@" ) > /dev/null 2>&1 ; then echo passed ; else echo failed ; fi
	)
}
rigAssert "a task list that cannot be built fails the print" "$( rigSync 1 --all-tasks --print-tasks )" failed
rigAssert "and fails a selection of projects" "$( MDSC_SELECT_PROJECTS=rig/one rigSync 1 --select-from-env --print-tasks )" failed
rigAssert "and fails the print of all tasks" "$( rigSync 1 --print-all-tasks )" failed
rigAssert "and lists no project as orphaned" "$( rigSync 1 --list-orphaned-projects )" failed
rigAssert "and fails the prune script" "$( rigSync 1 --script-prune-orphaned-projects )" failed
rigAssert "while an empty task list passes" "$( rigSync 0 --all-tasks --print-tasks )" passed

[ "$rigFail" = 0 ] || exit 1
echo "SYNC_TASK_STATUS: OK"
