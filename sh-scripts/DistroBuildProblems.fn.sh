#!/usr/bin/env bash

if [ -z "$MMDAPP" ] ; then
	set -e
	export MMDAPP="$( cd "$( dirname "$0" )/../../../.." && pwd )"
	echo "$0: Working in: $MMDAPP" >&2
	[ -d "$MMDAPP/.local" ] || ( echo "⛔ ERROR: expecting '.local' directory." >&2 && exit 1 )
fi

DistroBuildProblems(){
	local MDSC_CMD='DistroBuildProblems'
	[ -z "$MDSC_DETAIL" ] || echo "> $MDSC_CMD $(printf '%q ' "$@")" >&2

	set -e

	[ -n "$2" ] || { echo "$MDSC_CMD: ⛔ ERROR: stage name expected" >&2 ; set +e ; return 1 ; }
	local problemsFile="$MMDAPP/.local/output-cache/$2-problems.index.txt"
	[ "$2" != cached ] || problemsFile="$MMDAPP/.local/source-cache/$2-problems.index.txt"

	case "$1" in
		--add)
			[ $# -eq 6 ] || { echo "$MDSC_CMD: ⛔ ERROR: --add expects <stage> <check> <project> <file> <title>" >&2 ; set +e ; return 1 ; }
			local problemRow="$4"$'\t'"$5"$'\t'"$6"$'\t'"$3"
			local problemId
			problemId="$( printf '%s' "$problemRow" | cksum )"
			problemRow="${problemId%% *}"$'\t'"$problemRow"
			local problemsTries=0
			until mkdir "$problemsFile.lock" 2>/dev/null ; do
				[ $(( problemsTries += 1 )) -le 100 ] || { echo "$MDSC_CMD: lock held too long, writing past it: $problemsFile.lock" >&2 ; break ; }
				sleep 0.1
			done
			grep -qxF -- "$problemRow" "$problemsFile" 2>/dev/null || printf '%s\n' "$problemRow" >> "$problemsFile"
			rmdir "$problemsFile.lock" 2>/dev/null || :
			return 0
		;;
		--clear)
			[ $# -ge 3 ] && [ $# -le 5 ] || { echo "$MDSC_CMD: ⛔ ERROR: --clear expects <stage> <check> [<project> [<file>]]" >&2 ; set +e ; return 1 ; }
			[ -f "$problemsFile" ] || return 0
			local problemsKept problemsTries=0
			until mkdir "$problemsFile.lock" 2>/dev/null ; do
				[ $(( problemsTries += 1 )) -le 100 ] || { echo "$MDSC_CMD: lock held too long, writing past it: $problemsFile.lock" >&2 ; break ; }
				sleep 0.1
			done
			problemsKept="$( rowArgs="$#" rowCheck="$3" rowProject="$4" rowFile="$5" awk -F '\t' 'BEGIN { split(ENVIRON["rowProject"], rowList, "\n") ; for (rowNumber in rowList) rowNamed[rowList[rowNumber]] ; } $5 != ENVIRON["rowCheck"] || ( ENVIRON["rowArgs"] + 0 > 3 && ( !($2 in rowNamed) || ( ENVIRON["rowFile"] != "" && $3 != ENVIRON["rowFile"] ) ) )' "$problemsFile" )" || { rmdir "$problemsFile.lock" 2>/dev/null || : ; echo "$MDSC_CMD: ⛔ ERROR: cannot read $problemsFile" >&2 ; set +e ; return 1 ; }
			if [ -n "$problemsKept" ] ; then
				printf '%s\n' "$problemsKept" > "$problemsFile.new"
				mv -f -- "$problemsFile.new" "$problemsFile"
			else
				rm -f -- "$problemsFile"
			fi
			rmdir "$problemsFile.lock" 2>/dev/null || :
			return 0
		;;
		--print)
			[ ! -f "$problemsFile" ] || awk -F '\t' '{ print "Problem " $1 ": " $2 " " $3 ": " $4 }' "$problemsFile" >&2
			return 0
		;;
		*)
			echo "$MDSC_CMD: ⛔ ERROR: invalid option: $1" >&2
			set +e ; return 1
		;;
	esac
}

case "$0" in
	*/sh-scripts/DistroBuildProblems.fn.sh) 
		if [ -z "$1" ] || [ "$1" = "--help" ] ; then
			echo "📘 syntax: DistroBuildProblems.fn.sh --add <stage> <check> <project> <file> <title>" >&2
			echo "📘 syntax: DistroBuildProblems.fn.sh --clear <stage> <check> [<projects> [<file>]]" >&2
			echo "📘 syntax: DistroBuildProblems.fn.sh --print <stage>" >&2
			echo "📘 syntax: DistroBuildProblems.fn.sh --help" >&2
			exit 1
		fi

		DistroBuildProblems "$@"
	;;
esac
