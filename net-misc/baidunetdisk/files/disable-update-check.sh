#!/bin/sh
# Disable the bundled application update check so upgrades stay with Portage.
#
# core.asar schedules a check against the update service shortly after startup
# when $checkUpdate is true. Change the initializer to false so the periodic
# check does not run. The replacement keeps the original byte length so the
# asar file offsets stay unchanged.

set -eu

asar=$1
old='o().app.$checkUpdate=!0'
new='o().app.$checkUpdate=!1'

count=$(LC_ALL=C grep -aboF -- "${old}" "${asar}" | wc -l)
if [ "${count}" -ne 1 ]; then
	echo "expected one Baidu update-check initializer in ${asar}, found ${count}" >&2
	exit 1
fi

offset=$(LC_ALL=C grep -aboF -- "${old}" "${asar}" | cut -d: -f1)
printf '%s' "${new}" | dd of="${asar}" bs=1 seek="${offset}" conv=notrunc status=none
