#!/usr/bin/env bash
## Behavioural check on the build problem registry: DistroBuildProblems itself, and the image-prepare loop of
## BuildDistroFromSource recording a failed builder, running the rest, listing it and clearing it on a clean run.
rigSource="$( cd "$( dirname "$0" )/../../.." && pwd -P )" || exit 1
rigHere="$( cd "$( dirname "$0" )" && pwd -P )" || exit 1
rigRoot="$( mktemp -d "$rigHere/.rig-build-problems.XXXXXX" )" || exit 1
trap 'rm -rf -- "$rigRoot"' EXIT

export MDLT_ORIGIN="$rigSource" MMDAPP="$rigRoot" MDSC_BUILD_CONTINUE=
mkdir -p "$rigRoot/.local/output-cache" "$rigRoot/source/rig/alpha/builders/image-prepare" "$rigRoot/source/rig/beta/builders/image-prepare"
printf 'return 3\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
printf 'echo beta ran >&2\n' > "$rigRoot/source/rig/beta/builders/image-prepare/2000-fine.sh"

. "$rigSource/myx/myx.distro-system/sh-scripts/DistroBuildProblems.fn.sh" || exit 1
. "$rigSource/myx/myx.distro-source/sh-scripts/BuildDistroFromSource.fn.sh" || exit 1

DistroSystemContext(){ export MDSC_SOURCE="$rigRoot/source" MDSC_CACHED="$rigRoot/.local/output-cache/distro" ; }
Distro(){
	case "$1" in
		AllBuilders) printf '%s\n' "$rigRoot"/source/rig/*/builders/"$3"/*.sh ;;
		DistroImagePrepare|DistroSourcePrepare|DistroSourceProcess) ;;
		DistroBuildProblems) "$@" ;;
		Build*) set +e ; "$@" || return $? ;;
		ListDistroProjects) echo rig/one ;;
		ListDistroProvides) ;;
		*) echo "⛔ ERROR: rig has no $1" >&2 ; return 1 ;;
	esac
}
. "$( myx.common which lib/prefix )" || exit 1
Parallel(){ return 1 ; }
Async(){ return 1 ; }

rigPassCount=0 rigFailCount=0
rigAssert(){ ## what is asserted, got, want
	if [ "$2" = "$3" ] ; then
		printf '  PASS  %s\n' "$1" ; rigPassCount=$(( rigPassCount + 1 ))
	else
		printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3" ; rigFailCount=$(( rigFailCount + 1 ))
	fi
}
rigRegistry="$rigRoot/.local/output-cache/image-problems.index.txt"
rigRows(){ cut -f2- "$rigRegistry" 2>/dev/null | tr '\t\n' ' ;' ; }

( DistroBuildProblems --add image checkA rig/one builders/x.sh "first title" ) > /dev/null 2>&1
( DistroBuildProblems --add image checkA rig/one builders/x.sh "first title" ) > /dev/null 2>&1
rigAssert "the same problem added twice is held once" "$( rigRows )" "rig/one builders/x.sh first title checkA;"
rigAssert "a printed line names the ID, project, file and title" \
	"$( DistroBuildProblems --print image 2>&1 | grep -cE '^Problem [0-9]+: rig/one builders/x\.sh: first title$' )" "1"
( DistroBuildProblems --add image checkA rig/one builders/x.sh "second title" ) > /dev/null 2>&1
( DistroBuildProblems --add image checkB rig/one builders/x.sh "from b" ) > /dev/null 2>&1
( DistroBuildProblems --add image checkA rig/two builders/x.sh "other" ) > /dev/null 2>&1
rigAssert "one file holds several problems" "$( grep -c $'\trig/one\tbuilders/x.sh\t' "$rigRegistry" )" "3"
( DistroBuildProblems --clear image checkA rig/one builders/x.sh ) > /dev/null 2>&1
rigAssert "a clear removes only that check's entries for that project and file" \
	"$( rigRows )" "rig/one builders/x.sh from b checkB;rig/two builders/x.sh other checkA;"
( DistroBuildProblems --clear image checkB rig/one builders/x.sh ) > /dev/null 2>&1
( DistroBuildProblems --clear image checkA rig/two builders/x.sh ) > /dev/null 2>&1
rigAssert "a cleared registry prints nothing" "$( DistroBuildProblems --print image 2>&1 )" ""

for rigCheck in 3895-sync-export 3896-sync-built-exports ; do
	( DistroBuildProblems --add image "$rigCheck" rig/one gone/file "gone" ) > /dev/null 2>&1
	( DistroBuildProblems --add image "$rigCheck" rig/two held/file "held" ) > /dev/null 2>&1
	( . "$rigSource/myx/myx.distro-source/builders/image-prepare/$rigCheck.sh" ) > /dev/null 2>&1
	rigAssert "$rigCheck drops a removed declaration of a changed project, keeps an unchanged one" "$( rigRows )" "rig/two held/file held $rigCheck;"
	( DistroBuildProblems --clear image "$rigCheck" rig/two held/file ) > /dev/null 2>&1
done

( DistroBuildProblems --add image checkA rig/one x "one" ) > /dev/null 2>&1
( DistroBuildProblems --add image checkA rig/two x "two" ) > /dev/null 2>&1
( DistroBuildProblems --add image checkA rig/six x "six" ) > /dev/null 2>&1
( DistroBuildProblems --clear image checkA "" ) > /dev/null 2>&1
rigAssert "a clear of an empty project list removes nothing" "$( grep -c . "$rigRegistry" 2>/dev/null )" "3"
( DistroBuildProblems --clear image checkA $'rig/one\nrig/two' ) > /dev/null 2>&1
rigAssert "a clear of a project list removes those projects only" "$( rigRows )" "rig/six x six checkA;"
( DistroBuildProblems --clear image checkA ) > /dev/null 2>&1

mkdir "$rigRegistry.lock"
( DistroBuildProblems --add image checkA rig/one x "waits" ) > /dev/null 2>&1 &
sleep 1
rigAssert "a write waits while another one holds the registry" "$( rigRows )" ""
rmdir "$rigRegistry.lock"
wait
rigAssert "and lands once it is free" "$( rigRows )" "rig/one x waits checkA;"
mkdir "$rigRegistry.lock"
( DistroBuildProblems --clear image checkA ) > /dev/null 2>&1
rigAssert "a lock left behind delays a write and does not stop it" "$( rigRows )$( [ ! -d "$rigRegistry.lock" ] || echo held )" ""
for rigNumber in {10..49} ; do
	( DistroBuildProblems --add image checkA rig/one x "parallel $rigNumber" ) > /dev/null 2>&1 &
	( DistroBuildProblems --clear image checkB ) > /dev/null 2>&1 &
done
wait
rigAssert "parallel writes and clears keep every entry" "$( grep -c parallel "$rigRegistry" )" "40"
( DistroBuildProblems --clear image checkA ) > /dev/null 2>&1

rigOutput="$( BuildDistroFromSource --continue --only 2>&1 )" ; rigStatus=$?
rigAssert "the failed builder is registered by project and file" \
	"$( rigRows )" "rig/alpha builders/image-prepare/1000-broken.sh builder failed with status 3 BuildDistroFromSource;"
rigAssert "the builder after the failed one still runs" "$( grep -c 'beta ran$' <<< "$rigOutput" )" "1"
rigAssert "the problem is listed after All Builders passed" \
	"$( awk '/All Builders passed/ { passed = 1 } passed && /^Problem [0-9]+: rig\/alpha / { found++ } END { print found + 0 }' <<< "$rigOutput" )" "1"
rigAssert "the build still succeeds" "$rigStatus" "0"

printf 'false\ntrue\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
rigOutput="$( BuildDistroFromSource --only 2>&1 )" ; rigStatus=$?
rigAssert "a builder failing before its last command is registered, and stops the build" \
	"$(( rigStatus != 0 )) $( grep -c 'beta ran' <<< "$rigOutput" ) $( rigRows )" "1 0 rig/alpha builders/image-prepare/1000-broken.sh builder failed with status 1 BuildDistroFromSource;"
rigAssert "and lists it before stopping" "$( grep -c 'Problem [0-9]*: rig/alpha builders/image-prepare/' <<< "$rigOutput" )" "1"

printf 'return 0\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
rigOutput="$( BuildDistroFromSource --only 2>&1 )"
rigAssert "a clean rebuild clears the problem" "$( rigRows )$( grep -c '^Problem ' <<< "$rigOutput" )" "0"

. "$rigSource/myx/myx.distro-source/sh-scripts/BuildCachedFromSource.fn.sh" || exit 1
. "$rigSource/myx/myx.distro-source/sh-scripts/BuildOutputFromCached.fn.sh" || exit 1
mkdir -p "$rigRoot/.local/source-cache" "$rigRoot/source/rig/alpha/builders/source-prepare" "$rigRoot/source/rig/alpha/builders/source-process"
printf 'return 4\n' > "$rigRoot/source/rig/alpha/builders/source-prepare/1000-broken.sh"
printf 'return 5\n' > "$rigRoot/source/rig/alpha/builders/source-process/2000-broken.sh"

rigOutput="$( BuildCachedFromSource 2>&1 )" ; rigStatus=$?
rigAssert "a source step stops at a failed builder without --continue" "$(( rigStatus != 0 )) $( grep -c 'All Builders passed' <<< "$rigOutput" )" "1 0"
rigAssert "and lists it too" "$( grep -c 'Problem [0-9]*: rig/alpha builders/source-prepare/' <<< "$rigOutput" )" "1"
rigOutput="$( BuildCachedFromSource --continue 2>&1 )"
rigAssert "the source-prepare step registers in the source cache" \
	"$( cut -f2- "$rigRoot/.local/source-cache/cached-problems.index.txt" 2>/dev/null | tr '\t\n' ' ;' )" \
	"rig/alpha builders/source-prepare/1000-broken.sh builder failed with status 4 BuildCachedFromSource;"
rigAssert "and lists it after All Builders passed" "$( grep -c '^Problem [0-9]*: rig/alpha ' <<< "$rigOutput" )" "1"
rigOutput="$( BuildOutputFromCached --continue 2>&1 )"
rigAssert "the source-process step registers in the output cache" \
	"$( cut -f2- "$rigRoot/.local/output-cache/output-problems.index.txt" 2>/dev/null | tr '\t\n' ' ;' )" \
	"rig/alpha builders/source-process/2000-broken.sh builder failed with status 5 BuildOutputFromCached;"
rigAssert "the image step's summary lists the earlier steps too" \
	"$( BuildDistroFromSource --only 2>&1 | grep -c '^Problem [0-9]*: rig/alpha builders/source-' )" "2"

mv "$rigRoot/source/rig/alpha/builders/source-process/2000-broken.sh" "$rigRoot/source/rig/alpha/builders/source-process/2000-renamed.sh"
printf 'return 0\n' > "$rigRoot/source/rig/alpha/builders/source-process/2000-renamed.sh"
( BuildOutputFromCached ) > /dev/null 2>&1
rigAssert "a renamed builder leaves no entry behind" "$( grep -c . "$rigRoot/.local/output-cache/output-problems.index.txt" 2>/dev/null || : )" ""

( DistroBuildProblems --add image checkA rig/one 'dir\new' "backslash" ) > /dev/null 2>&1
( DistroBuildProblems --clear image checkA rig/one 'dir\new' ) > /dev/null 2>&1
rigAssert "a name holding a backslash clears" "$( grep -c backslash "$rigRegistry" 2>/dev/null || : )" ""

( DistroBuildProblems --add image checkA rig/one builders/x.sh "kept" ) > /dev/null 2>&1
chmod 200 "$rigRegistry"
( DistroBuildProblems --clear image checkB rig/one builders/x.sh || exit 1 ) > /dev/null 2>&1
rigStatus=$?
chmod 600 "$rigRegistry" 2>/dev/null
rigAssert "a clear that cannot read the registry fails and keeps it" "$(( rigStatus != 0 )) $( grep -c kept "$rigRegistry" 2>/dev/null )" "1 1"

Require(){ type "$1" > /dev/null ; }
printf 'false\ntrue\n' > "$rigRoot/source/rig/alpha/builders/source-prepare/1000-broken.sh"
printf 'echo stage two ran >&2\n' > "$rigRoot/source/rig/alpha/builders/source-process/2000-renamed.sh"
printf 'return 3\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
rigOutput="$( BuildDistroFromSource 2>&1 )" ; rigStatus=$?
rigAssert "the all-stages build stops at a failed source builder" "$(( rigStatus != 0 )) $( grep -c 'stage two ran$' <<< "$rigOutput" )" "1 0"
rigOutput="$( BuildDistroFromSource --continue 2>&1 )" ; rigStatus=$?
rigAssert "the all-stages build hands --continue to every stage" \
	"$rigStatus $( grep -c 'stage two ran$' <<< "$rigOutput" ) $( grep -c 'beta ran$' <<< "$rigOutput" )" "0 1 1"

if [ "$rigFailCount" -eq 0 ] ; then
	echo "BUILD PROBLEMS CHECK PASSED: $rigPassCount assertion(s)"
	exit 0
fi
echo "BUILD PROBLEMS CHECK FAILED: $rigFailCount of $(( rigPassCount + rigFailCount )) assertion(s)"
exit 1
