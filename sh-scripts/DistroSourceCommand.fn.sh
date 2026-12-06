#!/usr/bin/env bash

if [ -z "$MMDAPP" ] ; then
	set -e
	export MMDAPP="$( cd "$( dirname "$0" )/../../../.." && pwd )"
	echo "$0: Working in: $MMDAPP" >&2
	[ -d "$MMDAPP/.local" ] || ( echo "⛔ ERROR: expecting '.local' directory." >&2 && exit 1 )
fi

if [ -z "$MDLT_ORIGIN" ] || ! type DistroSystemContext >/dev/null 2>&1 ; then
	. "${MDLT_ORIGIN:=$MMDAPP/.local}/myx/myx.distro-system/sh-lib/SystemContext.include"
	DistroSystemContext --distro-from-source
fi

#
# Runs DistroCommand by compiling it's source code to a temporary folder 
#
DistroSourceCommand(){
	case "$1" in
		--help|--help-syntax)
			. "$MDLT_ORIGIN/myx/myx.distro-system/sh-lib/help/Help.DistroSourceCommand.include"
			return 0
		;;
	esac

	local MDSC_OUTPUT="${MDSC_OUTPUT:-$MMDAPP/.local/output-cache}"
	local MDSC_SOURCE="${MDSC_SOURCE:-$MMDAPP/source}"
	local MDSC_CACHED="${MDSC_CACHED:-$MMDAPP/.local/system-index}"

	local CHECK_DIR

	# [ -z "${ENV_DISTRO_SOURCE_JAVA-}" ] || { echo "⛔ ERROR: DistroSourceCommand." >&2; set +e; return 1 }

	set -e

	local CLS_PATH="$MDLT_ORIGIN/lib/lib.tukaani-xz-java/jars/org.tukaani.xz_1.10.0.jar:$MDLT_ORIGIN/lib/lib.apache-commons-compress/jars/commons-compress-1.12.jar"

	CHECK_DIR="$MDLT_ORIGIN/myx/myx.distro-system"
	if [ -f "$CHECK_DIR/bin/ru/myx/distro/DistroSourceCommand.class" ] ; then
		[ full != "$MDSC_DETAIL" ] || echo "> DistroSourceCommand: running java origin + local tools bin/" >&2
		java -cp "$CHECK_DIR/bin:$CLS_PATH" ru.myx.distro.DistroSourceCommand \
			--output-root "$MDSC_OUTPUT" \
			--source-root "$MDSC_SOURCE" \
			--cached-root "$MDSC_CACHED" \
			"$@"
		return 0
	fi

	CHECK_DIR="$MDLT_ORIGIN/temp/javac/myx/myx.distro-system/java"
	if [ -f "$CHECK_DIR/ru/myx/distro/DistroSourceCommand.class" ] ; then
		[ full != "$MDSC_DETAIL" ] || echo "> DistroSourceCommand: running java origin + local tools java/" >&2
		java -cp "$CHECK_DIR:$CLS_PATH" \
			ru.myx.distro.DistroSourceCommand \
			--output-root "$MDSC_OUTPUT" \
			--source-root "$MDSC_SOURCE" \
			--cached-root "$MDSC_CACHED" \
			"$@"
		return 0
	fi

	CHECK_DIR="$MDSC_CACHED/myx/myx.distro-system"
	if [ -f "$CHECK_DIR/java/ru/myx/distro/DistroSourceCommand.class" ] ; then
		[ full != "$MDSC_DETAIL" ] || echo "> DistroSourceCommand: running java cached + /java" >&2
		java -cp "$CHECK_DIR/java:$CLS_PATH" \
			ru.myx.distro.DistroSourceCommand \
			--output-root "$MDSC_OUTPUT" \
			--source-root "$MDSC_SOURCE" \
			--cached-root "$MDSC_CACHED" \
			"$@"
		return 0
	fi
	
	CHECK_DIR="$MDLT_ORIGIN/myx/myx.distro-system"
	if [ -f "$CHECK_DIR/java/ru/myx/distro/DistroSourceCommand.java" ] ; then
		[ full != "$MDSC_DETAIL" ] || echo "> DistroSourceCommand: running java origin + javac" >&2
		. "$MDLT_ORIGIN/myx/myx.distro-system/sh-lib/RunJavaClassSystem.include"
		RunJavaClassSystem \
			"myx/myx.distro-system" \
			ru.myx.distro.DistroSourceCommand \
			-cp "$CLS_PATH" \
			/Users/myx/Workspaces/ws-myx-devops/.local/lib/
			--output-root "$MDSC_OUTPUT" \
			--source-root "$MDSC_SOURCE" \
			--cached-root "$MDSC_CACHED" \
			"$@"
		return 0
	fi
	
	echo "DistroSourceCommand: No sources available, need to fetch!" >&2
	set +e ; return 1
}


case "$0" in
	*/sh-scripts/DistroSourceCommand.fn.sh) 
		# DistroSourceCommand.fn.sh --import-from-source --print-all-provides
		# DistroSourceCommand.fn.sh --import-from-source --select-all --print-provides-separate-lines
		# DistroSourceCommand.fn.sh -q --import-from-source --print-all-provides | sort
		# DistroSourceCommand.fn.sh -q --import-from-source --select-all --print-provides-separate-lines | sort
		
		# DistroSourceCommand.fn.sh --import-from-source --print-repo-provides lib
		# DistroSourceCommand.fn.sh --import-from-cached --print-repo-provides lib
		# DistroSourceCommand.fn.sh --import-from-source --select-repository lib --print-provides
		# DistroSourceCommand.fn.sh -q --import-from-source --select-repository lib --print-provides-separate-lines
		
		# DistroSourceCommand.fn.sh -q --import-from-source --select-project fleet3/cloud-infra/setup.assets-infra/setup.host-n1h1.example.org --print-provides-separate-lines
		# DistroSourceCommand.fn.sh -q --import-from-source --select-providers cloud-infra/setup.host-n1h1.example.org --print-provides-separate-lines
		# DistroSourceCommand.fn.sh -q --import-from-source --select-providers cloud-infra/setup.host-n1h1.example.org --select-required --print-provides-separate-lines
		
		# DistroSourceCommand.fn.sh --import-from-source --select-project lib/util.repository-lib --print-provides
		# DistroSourceCommand.fn.sh --import-from-source --select-providers fleet3/location-c1 --print-provides
		
		# DistroSourceCommand.fn.sh --import-from-cached --select-project lib/util.repository-lib --print-provides
		# DistroSourceCommand.fn.sh --import-from-cached --select-providers fleet3/location-c1 --print-provides
		
		# DistroSourceCommand.fn.sh --import-from-source --select-providers fleet3/location-c1 --print-selected 2> /dev/null
		# DistroSourceCommand.fn.sh --import-from-cached --select-providers fleet3/location-c1 --print-selected 2> /dev/null
		
		ENV_DISTRO_SOURCE_JAVA=javac \
		DistroSourceCommand "$@" --print ''
	;;
esac
