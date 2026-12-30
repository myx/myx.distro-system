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

mkdir -p "$rigRoot/source/rig/one" "$rigRoot/source/rig/two" "$rigRoot/.local/built/rig/one" "$rigRoot/.local/built/rig/two"
for rigDir in "$rigRoot/source" "$rigRoot/.local/built" ; do
	echo one > "$rigDir/rig/one/locked" ; chmod 000 "$rigDir/rig/one/locked" ; echo two > "$rigDir/rig/two/open"
done
for rigCheck in 3895-sync-export 3896-sync-built-exports ; do
	(
		MDSC_SOURCE="$rigRoot/source" MDSC_CACHED="$rigRoot/.local/none" MDSC_OUTPUT="$rigRoot/.local/built"
		Require(){ : ; }
		ListDistroProvides(){ printf '%s\n' "rig/one:locked:$rigCheck/one" "rig/two:open:$rigCheck/two" ; }
		Distro(){ case "$1" in ListDistroProvides) ListDistroProvides ;; DistroBuildProblems) "$@" ;; *) echo rig/one ;; esac ; }
		set -e -o pipefail ; . "$rigSource/myx/myx.distro-source/builders/image-prepare/$rigCheck.sh"
	) > /dev/null 2>&1
	rigStatus=$?
	rigAssert "$rigCheck copies the later project past a failed one, and lists the failed one" \
		"$rigStatus $( cat "$rigRoot/.local/output-cache/export/$rigCheck/two" 2>/dev/null ) $( rigRows )" "0 two rig/one locked export not copied $rigCheck;"
	( DistroBuildProblems --clear image "$rigCheck" ) > /dev/null 2>&1
done

rigStatus="$( bash -c '. "$( myx.common which lib/parallel )" ; . "$( myx.common which lib/prefix )" ; rigItem(){ [ bad != "$1" ] ; } ; printf "bad\ngood\n" | Parallel Prefix -1 rigItem > /dev/null 2>&1 ; echo $?' )"
rigAssert "a failed item of a Parallel Prefix builder fails the run" "$rigStatus" "123"

rigBuilder(){ ## stage folder and builder name; rigListed holds what the listings answer
	(
		MDSC_SOURCE="$rigRoot/source" MDSC_CACHED="$rigRoot/.local/none" MDSC_OUTPUT="$rigRoot/.local/built" BUILD_STAMP=
		unset -f Parallel ; . "$( myx.common which lib/parallel )"
		Distro(){ case "$1" in ListDistroProvides|ListDistroDeclares) printf '%s\n' "$rigListed" ;; DistroBuildProblems) "$@" ;; *) printf '%s\n' rig/one rig/two rig/three ;; esac ; }
		Require(){ : ; } ; ListDistroProvides(){ printf '%s\n' "$rigListed" ; }
		export GIT_CEILING_DIRECTORIES="$rigRoot"
		set -e -o pipefail ; . "$rigSource/myx/myx.distro-source/builders/$1.sh"
	) > /dev/null 2>&1
}
rigStageRows(){ cut -f2- "$rigRoot/.local/$2/$1-problems.index.txt" 2>/dev/null | sort | tr '\t\n' ' ;' ; }

mkdir -p "$rigRoot/source/rig/three" "$rigRoot/.local/source-cache"
rigListed=$'rig/one:locked:t\nrig/three:missing:t\nrig/two:open:t'
rigBuilder source-process/2801-copy-exports ; rigStatus=$?
rigAssert "a missing and an uncopied export are listed by project, and the others are copied" \
	"$rigStatus $( cat "$rigRoot/.local/built/distro/rig/two/open" 2>/dev/null ) $( rigStageRows output output-cache )" \
	"0 two rig/one locked export not copied 2801-copy-exports;rig/three missing export file not found 2801-copy-exports;"
( DistroBuildProblems --clear output 2801-copy-exports ) > /dev/null 2>&1

printf 'abc\n' > "$rigRoot/source/rig/one/build.number" ; printf '4\n' > "$rigRoot/source/rig/two/build.number"
rigListed=$'rig/one build.number\nrig/two build.number'
rigBuilder source-prepare/1201-increment ; rigStatus=$?
rigAssert "a bad build.number is listed, and the next project is still incremented" \
	"$rigStatus $( cat "$rigRoot/source/rig/two/build.number" ) $( rigStageRows cached source-cache )" "0 5 rig/one build.number not an integer 1201-increment;"
( DistroBuildProblems --clear cached 1201-increment ) > /dev/null 2>&1

mkdir -p "$rigRoot/source/rig/two/sh-scripts" ; : > "$rigRoot/source/rig/two/sh-scripts/RigCommand.fn.sh" ; chmod +x "$rigRoot/source/rig/two/sh-scripts/RigCommand.fn.sh"
rigListed=$'rig/one sh one\nrig/two sh-scripts'
rigBuilder source-prepare/1901-make-commands-no-delete ; rigStatus=$?
rigAssert "a commands row that holds a space is listed, and the other projects are indexed" \
	"$rigStatus $( grep -c '^rig/two RigCommand ' "$rigRoot/.local/distro-commands.txt" 2>/dev/null ) $( rigStageRows cached source-cache )" \
	"0 1 rig/one sh custom-commands-path row holds a space 1901-make-commands-no-delete;"
( DistroBuildProblems --clear cached 1901-make-commands-no-delete ) > /dev/null 2>&1

mkdir -p "$rigRoot/source/rig/one/host/tarball" "$rigRoot/source/rig/two/host/tarball"
echo one > "$rigRoot/source/rig/one/host/tarball/locked" ; chmod 000 "$rigRoot/source/rig/one/host/tarball/locked"
echo two > "$rigRoot/source/rig/two/host/tarball/open"
rigListed=$'rig/one project-source.tgz\nrig/two project-source.tgz'
rigBuilder source-process/2211-project-source ; rigStatus=$?
rigAssert "a project whose source is not packed is listed, and the next one is packed" \
	"$rigStatus $( tar -tzf "$rigRoot/.local/built/distro/rig/two/project-source.tgz" 2>/dev/null | grep -c 'host/tarball/open$' ) $( rigStageRows output output-cache )" \
	"0 1 rig/one project-source.tgz archive not packed 2211-project-source;"
( DistroBuildProblems --clear output 2211-project-source ) > /dev/null 2>&1

rigListed=$'rig/one host-tarball.tbz\nrig/two host-tarball.tbz'
rigBuilder source-process/2211-host-tarball ; rigStatus=$?
rigAssert "a project whose host tarball is not packed is listed, and the next one is packed" \
	"$rigStatus $( tar -tjf "$rigRoot/.local/built/distro/rig/two/host-tarball.tbz" 2>/dev/null | grep -c 'open$' ) $( rigStageRows output output-cache )" \
	"0 1 rig/one host-tarball.tbz archive not packed 2211-host-tarball;"
( DistroBuildProblems --clear output 2211-host-tarball ) > /dev/null 2>&1
chmod 600 "$rigRoot/source/rig/one/host/tarball/locked"

mkdir -p "$rigRoot/.local/built/distro/rig/one/merged" "$rigRoot/.local/built/distro/rig/two" "$rigRoot/.local/built/distro/rig/three"
echo part > "$rigRoot/source/rig/three/part.sh"
printf 'kept\n' > "$rigRoot/source/rig/three/locked.sh" ; chmod 000 "$rigRoot/source/rig/three/locked.sh"
rigListed=$'rig/one:part.sh:merged\nrig/three:locked.sh:merged\nrig/two:part.sh:merged'
rigBuilder source-process/2301-merge-scripts ; rigStatus=$?
rigAssert "a merge that cannot write or cannot read a part is listed, and the next one is merged" \
	"$rigStatus $( grep -c '^part$' "$rigRoot/.local/built/distro/rig/two/merged" 2>/dev/null ) $( rigStageRows output output-cache )" \
	"0 1 rig/one merged scripts not merged 2301-merge-scripts;rig/three merged scripts not merged 2301-merge-scripts;"
( DistroBuildProblems --clear output 2301-merge-scripts ) > /dev/null 2>&1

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

rigOutput="$( BuildDistroFromSource --only 2>&1 )" ; rigStatus=$?
rigAssert "the failed builder is registered by project and file" \
	"$( rigRows )" "rig/alpha builders/image-prepare/1000-broken.sh builder failed with status 3 BuildDistroFromSource;"
rigAssert "the builder after the failed one still runs" "$( grep -c 'beta ran$' <<< "$rigOutput" )" "1"
rigAssert "the problem is listed after All Builders passed" \
	"$( awk '/All Builders passed/ { passed = 1 } passed && /^Problem [0-9]+: rig\/alpha / { found++ } END { print found + 0 }' <<< "$rigOutput" )" "1"
rigAssert "the build still succeeds" "$rigStatus" "0"

printf 'false\ntrue\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
rigOutput="$( BuildDistroFromSource --only 2>&1 )" ; rigStatus=$?
rigAssert "a builder failing before its last command is registered, and the build goes on" \
	"$rigStatus $( grep -c 'beta ran' <<< "$rigOutput" ) $( rigRows )" "0 1 rig/alpha builders/image-prepare/1000-broken.sh builder failed with status 1 BuildDistroFromSource;"
rigAssert "and it is listed" "$( grep -c 'Problem [0-9]*: rig/alpha builders/image-prepare/' <<< "$rigOutput" )" "1"

printf 'return 0\n' > "$rigRoot/source/rig/alpha/builders/image-prepare/1000-broken.sh"
rigOutput="$( BuildDistroFromSource --only 2>&1 )"
rigAssert "a clean rebuild clears the problem" "$( rigRows )$( grep -c '^Problem ' <<< "$rigOutput" )" "0"

. "$rigSource/myx/myx.distro-source/sh-scripts/BuildCachedFromSource.fn.sh" || exit 1
. "$rigSource/myx/myx.distro-source/sh-scripts/BuildOutputFromCached.fn.sh" || exit 1
mkdir -p "$rigRoot/.local/source-cache" "$rigRoot/source/rig/alpha/builders/source-prepare" "$rigRoot/source/rig/alpha/builders/source-process"
printf 'return 4\n' > "$rigRoot/source/rig/alpha/builders/source-prepare/1000-broken.sh"
printf 'return 5\n' > "$rigRoot/source/rig/alpha/builders/source-process/2000-broken.sh"

rigOutput="$( BuildCachedFromSource 2>&1 )" ; rigStatus=$?
rigAssert "a source step goes on past a failed builder" "$rigStatus $( grep -c 'All Builders passed' <<< "$rigOutput" )" "0 1"
rigAssert "and lists it too" "$( grep -c 'Problem [0-9]*: rig/alpha builders/source-prepare/' <<< "$rigOutput" )" "1"
rigOutput="$( BuildCachedFromSource --continue 2>&1 )"
rigAssert "the source-prepare step registers in the source cache" \
	"$( cut -f2- "$rigRoot/.local/source-cache/cached-problems.index.txt" 2>/dev/null | tr '\t\n' ' ;' )" \
	"rig/alpha builders/source-prepare/1000-broken.sh builder failed with status 4 BuildCachedFromSource;"
rigAssert "and lists it after All Builders passed" "$( grep -c '^Problem [0-9]*: rig/alpha ' <<< "$rigOutput" )" "1"
rigOutput="$( BuildOutputFromCached 2>&1 )"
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
rigAssert "the all-stages build goes on past failed builders of two stages and lists both" \
	"$rigStatus $( grep -c 'stage two ran$' <<< "$rigOutput" ) $( grep -c 'beta ran$' <<< "$rigOutput" ) $( grep -E '^Problem [0-9]+: rig/alpha builders/(source-prepare|image-prepare)/' <<< "$rigOutput" | sort -u | grep -c . )" "0 1 1 2"
rigOutput="$( BuildDistroFromSource --continue 2>&1 )" ; rigStatus=$?
rigAssert "the all-stages build still accepts --continue" \
	"$rigStatus $( grep -c 'stage two ran$' <<< "$rigOutput" ) $( grep -c 'beta ran$' <<< "$rigOutput" )" "0 1 1"

mkdir -p "$rigRoot/java" "$rigRoot/packed/rig/one/data" "$rigRoot/packed/rig/two/data"
echo one > "$rigRoot/packed/rig/one/data/locked" ; chmod 000 "$rigRoot/packed/rig/one/data/locked"
echo two > "$rigRoot/packed/rig/two/data/open"
cat > "$rigRoot/java/RigPack.java" <<'RIGPACK'
import java.lang.reflect.*;
import java.nio.file.Paths;
import java.util.*;
import ru.myx.distro.prepare.*;
public class RigPack {
	static Field rigField(Class<?> type, String name) throws Exception {
		for (; type != null; type = type.getSuperclass()) {
			for (Field field : type.getDeclaredFields()) {
				if (field.getName().equals(name)) { field.setAccessible(true); return field; }
			}
		}
		throw new NoSuchFieldException(name);
	}
	@SuppressWarnings("unchecked")
	public static void main(String[] args) throws Throwable {
		Repository repository = new Repository("rig", null, new Distro());
		Constructor<Project> project = Project.class.getDeclaredConstructor(String.class, Properties.class, Repository.class);
		project.setAccessible(true);
		Constructor<?> maker = Class.forName("ru.myx.distro.MakePackagesFromFolders").getDeclaredConstructor();
		maker.setAccessible(true);
		if (args.length > 1) {
			for (String name : new String[] { "one", "two" }) project.newInstance(name, new Properties(), repository);
			Class<?> source = Class.forName("ru.myx.distro.DistroSourceCommand");
			Constructor<?> command = source.getDeclaredConstructor();
			command.setAccessible(true);
			Object sync = command.newInstance();
			rigField(source, "console").set(sync, new ConsoleOutput());
			rigField(source, "repositories").set(sync, repository.distro);
			rigField(source, "cachedRoot").set(sync, Paths.get(args[0]));
			rigField(source, "outputRoot").set(sync, Paths.get(args[1]));
			source.getMethod("doSyncDistroFromCached").invoke(sync);
			return;
		}
		Object context = maker.newInstance();
		rigField(context.getClass(), "console").set(context, new ConsoleOutput());
		rigField(context.getClass(), "cachedRoot").set(context, Paths.get(args[0]));
		Collection<Project> queue = (Collection<Project>) rigField(context.getClass(), "buildQueue").get(context);
		for (String name : new String[] { "one", "two" }) queue.add(project.newInstance(name, new Properties(), repository));
		for (Method method : context.getClass().getMethods()) {
			if (method.getName().equals("execute") && method.getParameterCount() == 1) { method.invoke(context, context); return; }
		}
	}
}
RIGPACK
rigJars="$rigSource/lib/lib.tukaani-xz-java/jars/org.tukaani.xz_1.10.0.jar:$rigSource/lib/lib.apache-commons-compress/jars/commons-compress-1.12.jar"
javac -nowarn -cp "$rigJars" -d "$rigRoot/java/bin" -sourcepath "$rigSource/myx/myx.distro-system/java" "$rigRoot/java/RigPack.java" "$rigSource/myx/myx.distro-system/java/ru/myx/distro/MakePackagesFromFolders.java" "$rigSource/myx/myx.distro-system/java/ru/myx/distro/DistroSourceCommand.java" || exit 1
rigOutput="$( java -cp "$rigRoot/java/bin:$rigJars" RigPack "$rigRoot/packed" 2>&1 )" ; rigStatus=$?
rigAssert "packaging goes on past a failed project, fails at the end and names it" \
	"$(( rigStatus != 0 )) $( ls "$rigRoot/packed/rig/two" | grep -q '^data\.' && echo 1 ) $( grep -c 'not packed: rig/one$' <<< "$rigOutput" )" "1 1 1"

mkdir -p "$rigRoot/synced/distro" "$rigRoot/packed/rig/one" "$rigRoot/packed/rig/two"
echo one > "$rigRoot/packed/rig/one/java.jar" ; chmod 000 "$rigRoot/packed/rig/one/java.jar"
echo two > "$rigRoot/packed/rig/two/java.jar"
rigOutput="$( java -cp "$rigRoot/java/bin:$rigJars" RigPack "$rigRoot/packed" "$rigRoot/synced" 2>&1 )" ; rigStatus=$?
rigAssert "the distro sync goes on past a failed project, fails at the end and names it" \
	"$(( rigStatus != 0 )) $( cat "$rigRoot/synced/distro/rig/two/java.jar" 2>/dev/null ) $( grep -c 'not synced: rig/one$' <<< "$rigOutput" )" "1 two 1"

if [ "$rigFailCount" -eq 0 ] ; then
	echo "BUILD PROBLEMS CHECK PASSED: $rigPassCount assertion(s)"
	exit 0
fi
echo "BUILD PROBLEMS CHECK FAILED: $rigFailCount of $(( rigPassCount + rigFailCount )) assertion(s)"
exit 1
