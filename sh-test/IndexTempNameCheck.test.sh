#!/usr/bin/env bash
## Behavioural check: two writers of one index file, started at once from one shell, both succeed,
## leave no temp file, and give the file the mode a plain redirection gives.
rigSource="$( cd "$( dirname "$0" )/../../.." && pwd -P )" || exit 1
rigHere="$( cd "$( dirname "$0" )" && pwd -P )" || exit 1
rigRoot="$( mktemp -d "$rigHere/.rig-index-temp.XXXXXX" )" || exit 1
trap 'rm -rf -- "$rigRoot"' EXIT
umask 022

rigSystem="$rigSource/myx/myx.distro-system"
rigOrigin="$rigRoot/origin/myx"
mkdir -p "$rigOrigin/myx.distro-system/sh-lib/system-context" "$rigOrigin/myx.distro-source/sh-lib/source-context" \
	"$rigOrigin/myx.distro-source/sh-lib/source-prepare" "$rigRoot/source/rig/one" || exit 1
: > "$rigRoot/source/rig/one/project.inf"
cp "$rigSystem/sh-lib/SystemContext.UseStandardOptions.include" "$rigOrigin/myx.distro-system/sh-lib/" || exit 1
for rigStub in \
	myx.distro-system/sh-lib/system-context/IndexNoCacheDistroOwned.include \
	myx.distro-system/sh-lib/system-context/IndexNoCacheProjectOwned.include \
	myx.distro-source/sh-lib/source-context/ScanSourceActions.include \
	myx.distro-source/sh-lib/source-context/ScanSourceBuilders.include \
	myx.distro-source/sh-lib/source-prepare/ScanSourceNamespaces.include
do
	printf '%s\n' 'sleep 0.3 ; echo "rig row"' > "$rigOrigin/$rigStub"
done

export MMDAPP="$rigRoot" MDSC_SOURCE="$rigRoot/source" MDSC_CACHED="$rigRoot/cached" MDSC_PRJ_NAME=rig/one
unset BUILD_STAMP MDSC_NO_CACHE MDSC_NO_INDEX MDSC_DETAIL MDSC_MEMORY

## a generator that writes the distro index itself
rigOwned(){
	local idx=declares env=MDSC_IDODCL cmd=cat rigName="$1"
	set --
	DistroSystemContext(){ sleep 0.3 ; echo 'PRJ-DCL-rig/one=rig/one:value' ; }
	MDLT_ORIGIN="$rigSource"
	. "$rigSystem/sh-lib/system-context/$rigName.include"
}
## a cache miss that writes the cache file
rigMiss(){
	local idx=declares env=MDSC_IDODCL cmd=cat cacheFile="$MDSC_CACHED/$1.txt" rigName="$1"
	set --
	MDLT_ORIGIN="$rigRoot/origin"
	. "$rigSystem/sh-lib/system-context/$rigName.include"
}
rigLister(){
	MDLT_ORIGIN="$rigRoot/origin"
	. "$rigSystem/sh-scripts/$1.fn.sh"
	"$1"
}

rigPass=0 rigFail=0
rigTwice(){ ## the file written, the call
	local rigTarget="$1" rigFirst rigSecond rigBad=
	shift
	rm -rf -- "$MDSC_CACHED"
	mkdir -p "$MDSC_CACHED" || exit 1
	( "$@" ) > "$rigRoot/first.log" 2>&1 & rigFirst=$!
	( "$@" ) > "$rigRoot/second.log" 2>&1 & rigSecond=$!
	wait "$rigFirst" || rigBad="first writer failed"
	wait "$rigSecond" || rigBad="second writer failed"
	! grep -q '^mv: ' "$rigRoot/first.log" "$rigRoot/second.log" || rigBad="rename failed"
	[ -s "$MDSC_CACHED/$rigTarget" ] || rigBad="no file"
	[ -z "$( find "$MDSC_CACHED" -name '*.tmp*' )" ] || rigBad="temp file left"
	[ -n "$( find "$MDSC_CACHED/$rigTarget" -perm 644 2> /dev/null )" ] || rigBad="${rigBad:-mode is not 644}"
	if [ -z "$rigBad" ] ; then
		rigPass=$(( rigPass + 1 ))
	else
		rigFail=$(( rigFail + 1 )) ; echo "FAIL $* -- $rigBad" ; cat "$rigRoot/first.log" "$rigRoot/second.log"
	fi
}

rigTwice distro-index.env.inf rigOwned IndexNoCacheDistroOwned
rigTwice distro-index.env.inf rigOwned IndexNoCacheProjectOwned
rigTwice IndexCacheMissDistro.txt rigMiss IndexCacheMissDistro
rigTwice IndexCacheMissProject.txt rigMiss IndexCacheMissProject
rigTwice distro-actions.txt rigLister AllActions
rigTwice distro-builders.txt rigLister AllBuilders
rigTwice distro-namespaces.txt rigLister AllNamespaces

[ "$rigFail" = 0 ] || { echo "INDEX_TEMP_NAME: $rigFail failed, $rigPass passed" ; exit 1 ; }
echo "INDEX_TEMP_NAME: OK, $rigPass writer(s)"
