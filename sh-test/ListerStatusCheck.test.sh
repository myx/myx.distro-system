#!/usr/bin/env bash
## Behavioural check: an index call that fails makes the lister fail, for every branch that answers from the index,
## for the hand-off of a selecting call, and in the merged index generator.
## A failed index call ends with set +e, so a fixed "return 0" after it reports success.
rigSource="$( cd "$( dirname "$0" )/../../.." && pwd -P )" || exit 1
rigHere="$( cd "$( dirname "$0" )" && pwd -P )" || exit 1
rigRoot="$( mktemp -d "$rigHere/.rig-lister-status.XXXXXX" )" || exit 1
trap 'rm -rf -- "$rigRoot"' EXIT

export MDLT_ORIGIN="$rigSource" MMDAPP="$rigRoot" MDSC_SELECT_PROJECTS=rig/one

rigPass=0 rigFail=0
rigList(){
	(
		export rigListStatus="$1"
		shift
		. "$rigSource/myx/myx.distro-system/sh-scripts/$1.fn.sh" > /dev/null 2>&1 || exit 1
		DistroSystemContext(){ set +e ; return "$rigListStatus" ; }
		Distro(){ set +e ; return "$rigListStatus" ; }
		if ( "$@" ) > /dev/null 2>&1 ; then echo passed ; else echo failed ; fi
	)
}

while IFS= read -r rigLine ; do
	if [ "$( rigList 1 $rigLine ) $( rigList 0 $rigLine )" = "failed passed" ] ; then
		rigPass=$(( rigPass + 1 ))
	else
		rigFail=$(( rigFail + 1 )) ; echo "FAIL $rigLine"
	fi
done <<'EOF'
ListDistroKeywords --all-keywords
ListDistroKeywords --all-keywords-merged
ListDistroKeywords --all-filter-and-cut rig
ListDistroKeywords --select-from-env --filter-and-cut rig
ListDistroKeywords --select-from-env --merge-sequence
ListDistroKeywords --select-from-env
ListDistroProvides --all-provides
ListDistroProvides --all-provides-merged
ListDistroProvides --all-filter-and-cut rig
ListDistroProvides --select-from-env --filter-and-cut rig
ListDistroProvides --all-unroll-filter-and-cut rig
ListDistroProvides --select-from-env --unroll-filter-and-cut rig
ListDistroProvides --select-from-env --unroll-filter-and-cut-merged rig
ListDistroProvides --select-from-env --merge-sequence
ListDistroProvides --select-from-env
ListDistroProjects --projects rig
ListDistroProjects --provides rig:
ListDistroProjects --provides rig
ListDistroProjects --merged-provides rig:
ListDistroProjects --merged-provides rig
ListDistroProjects --declares rig:
ListDistroProjects --declares rig
ListDistroProjects --keywords rig:
ListDistroProjects --keywords rig
ListDistroProjects --merged-keywords rig:
ListDistroProjects --merged-keywords rig
ListDistroProjects --required
ListDistroProjects --affected
ListDistroSequence --all
ListDistroSequence --all-projects
ListDistroSequence --select-from-env
ListDistroDeclares --select-all
ListDistroKeywords --select-all
ListDistroProvides --select-all
ListDistroSequence --select-all
EOF

rigMerged(){
	(
		export rigListStatus="$1"
		DistroSystemContext(){ set +e ; return "$rigListStatus" ; }
		rigRun(){
			local idx=declares-merged env=MDSC_IDMDCL cmd=cat
			. "$rigSource/myx/myx.distro-system/sh-lib/system-context/IndexNoCacheDistroMerged.include"
		}
		if ( rigRun ) > /dev/null 2>&1 ; then echo passed ; else echo failed ; fi
	)
}
if [ "$( rigMerged 1 ) $( rigMerged 0 )" = "failed passed" ] ; then
	rigPass=$(( rigPass + 1 ))
else
	rigFail=$(( rigFail + 1 )) ; echo "FAIL IndexNoCacheDistroMerged"
fi

[ "$rigFail" = 0 ] || { echo "LISTER_STATUS: $rigFail failed, $rigPass passed" ; exit 1 ; }
echo "LISTER_STATUS: OK, $rigPass branch(es)"
