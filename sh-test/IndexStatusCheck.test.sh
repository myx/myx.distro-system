#!/usr/bin/env bash
#
# Every index operation that runs a command on an index returns that command's status, on every
# path: the value cached in the environment, the cached file, a cache miss and no cache at all.

set -u

packageRoot="$( cd "$( dirname "$0" )/.." && pwd )"
checkRoot="$( mktemp -d "$packageRoot/sh-test/IndexStatusCheck.XXXXXX" )"
trap 'rm -rf -- "$checkRoot"' EXIT
failCount=0

# the package under check, with generators that only print one row
libRoot="$checkRoot/origin/myx/myx.distro-system/sh-lib"
mkdir -p "$libRoot/system-context"
cp "$packageRoot/sh-lib/SystemContext.include" "$libRoot/"
cp "$packageRoot"/sh-lib/system-context/IndexCacheMiss*.include "$libRoot/system-context/"
for genName in DistroProjects BuildSequence DistroOwned DistroMerged ProjectOwned ProjectMerged ; do
	echo 'echo "ns/one ns/one"' > "$libRoot/system-context/IndexNoCache$genName.include"
done

# $1 the folder of the cached files, $2 the cache option; the rest is the call
indexCall(){
	local cacheRoot="$1" cacheOption="$2" ; shift 2
	(
		MMDAPP="$checkRoot" ; MDLT_ORIGIN="$checkRoot/origin"
		. "$checkRoot/origin/myx/myx.distro-system/sh-lib/SystemContext.include"
		MDSC_CACHED="$cacheRoot" ; MDSC_NO_CACHE="$cacheOption" ; MDSC_CMD=check ; MDSC_DETAIL="" ; BUILD_STAMP="" ; selectRows="ns/one"
		# the package is run the way a console runs it: unset names are empty, no abort on a failure
		set +eu
		"$@"
	) > /dev/null 2>&1
}

# $1 row name, $2 the status the command ends with, then the folder, the cache option and the call
check(){
	local rowName="$1" wantStatus="$2" gotStatus=0 ; shift 2
	indexCall "$@" || gotStatus=$?
	if [ "$(( wantStatus != 0 ))" = "$(( gotStatus != 0 ))" ] ; then
		echo "ok   $rowName"
	else
		echo "FAIL $rowName: status $gotStatus"
		failCount=$(( failCount + 1 ))
	fi
}

# fresh cached files: each is newer than the build stamp beside it
freshCache(){
	rm -rf -- "$checkRoot/cached" "$checkRoot/empty"
	mkdir -p "$checkRoot/cached/ns/one" "$checkRoot/empty"
	touch -t 200001010000 "$checkRoot/cached/build-time-stamp.txt"
	echo "ns/one ns/one" > "$checkRoot/cached/distro-provides.txt"
	echo "ns/one ns/one" > "$checkRoot/cached/distro-sequence.txt"
	echo "ns/one ns/one" > "$checkRoot/cached/ns/one/project-provides.txt"
}

envCached(){ MDSC_IDOPRV="$checkRoot/cached/distro-provides.txt" ; DistroSystemContext "$@" ; }

for wantStatus in 0 1 ; do
	endText="END { exit $wantStatus }"
	freshCache
	check "value in the environment, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" envCached --index-provides awk "$endText"
	check "cached file, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" DistroSystemContext --index-provides awk "$endText"
	check "cache miss, command ends $wantStatus" $wantStatus "$checkRoot/empty" "" DistroSystemContext --index-provides awk "$endText"
	check "no cache, command ends $wantStatus" $wantStatus "$checkRoot/empty" --no-cache DistroSystemContext --index-provides awk "$endText"
	check "selected projects, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" DistroSystemContext --intersect-index-provides selectRows awk "$endText"
	check "unrolled filter, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" DistroSystemContext --unroll-filter-index-provides ns/ awk "$endText"
	check "unrolled match, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" DistroSystemContext --unroll-filter-match-index-provides selectRows awk "$endText"
	check "project cached file, command ends $wantStatus" $wantStatus "$checkRoot/cached" "" DistroSystemContext --project-index-provides ns/one awk "$endText"
	freshCache
	check "project cache miss, command ends $wantStatus" $wantStatus "$checkRoot/empty" "" DistroSystemContext --project-index-provides ns/one awk "$endText"
	check "project no cache, command ends $wantStatus" $wantStatus "$checkRoot/empty" --no-cache DistroSystemContext --project-index-provides ns/one awk "$endText"
done

echo "$failCount failed"
[ "$failCount" = 0 ]
