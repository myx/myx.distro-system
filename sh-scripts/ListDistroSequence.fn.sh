#!/usr/bin/env bash

if [ -z "$MMDAPP" ] ; then
	set -e
	export MMDAPP="$( cd "$( dirname "$0" )/../../../.." && pwd )"
	echo "$0: Working in: $MMDAPP" >&2
	[ -d "$MMDAPP/.local" ] || ( echo "⛔ ERROR: expecting '.local' directory." >&2 && exit 1 )
fi

ListDistroSequence(){
	local MDSC_CMD='ListDistroSequence'
	[ -z "$MDSC_DETAIL" ] || echo "> $MDSC_CMD $(printf '%q ' "$@")" >&2

	. "$MDLT_ORIGIN/myx/myx.distro-system/sh-lib/SystemContext.UseStandardOptions.include"

	local filterProjects=""

	set -e

	while true ; do
		case "$1" in
			--all)
				shift
				if [ -n "$1" ] ; then
					echo "$MDSC_CMD: ⛔ ERROR: --all. no extra options allowed" >&2
					set +e ; return 1
				fi

				DistroSystemContext --index-sequence-joined cat
				return 0
			;;
			--all-projects)
				shift
				if [ -n "$1" ] ; then
					echo "$MDSC_CMD: ⛔ ERROR: --all-projects. no extra options allowed" >&2
					set +e ; return 1
				fi

				DistroSystemContext --index-sequence cat
				return 0
			;;
			--select-from-env)
				if [ -z "${MDSC_SELECT_PROJECTS:0:1}" ] ; then
					echo "$MDSC_CMD: ⛔ ERROR: $1: no projects selected!" >&2
					set +e ; return 1
				fi
				shift; break
			;;
			--*)
				Distro ListDistroProjects --select-execute-default ListDistroSequence "$@"
				return 0
			;;
			*)
				echo "$MDSC_CMD: ⛔ ERROR: invalid option: $1" >&2
				set +e ; return 1
				;;
		esac
	done

	if [ -z "${MDSC_SELECT_PROJECTS:0:1}" ] ; then
		echo "$MDSC_CMD: ⛔ ERROR: no projects selected!" >&2
		set +e ; return 1
	fi

	DistroSystemContext --intersect-index-sequence MDSC_SELECT_PROJECTS cat
	return 0
}

case "$0" in
	*/sh-scripts/ListDistroSequence.fn.sh) 
		if [ -z "$1" ] || [ "$1" = "--help" ] ; then
			echo "📘 syntax: ListDistroSequence.fn.sh [<options>] --all" >&2
			echo "📘 syntax: ListDistroSequence.fn.sh [<options>] --all-projects" >&2
			echo "📘 syntax: ListDistroSequence.fn.sh --help" >&2
			if [ "$1" = "--help" ] ; then
				. "$MDLT_ORIGIN/myx/myx.distro-system/sh-lib/help/Help.ListDistroSequence.include"
				. "$MDLT_ORIGIN/myx/myx.distro-system/sh-lib/help/HelpSelectProjects.include"
			fi
			exit 1
		fi
		
		if [ -z "$MDLT_ORIGIN" ] || ! type DistroSystemContext >/dev/null 2>&1 ; then
			. "${MDLT_ORIGIN:=$MMDAPP/.local}/myx/myx.distro-system/sh-lib/SystemContext.include"
			DistroSystemContext --distro-path-auto
		fi

		ListDistroSequence "$@"
	;;
esac
