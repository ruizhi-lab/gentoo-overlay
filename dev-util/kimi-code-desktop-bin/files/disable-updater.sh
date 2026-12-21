#!/bin/sh
# Disable the bundled electron-updater so upgrades stay with Portage.
#
# Its Debian updater would otherwise download a .deb and run dpkg/apt through
# sudo or pkexec, replacing Portage-owned files under /opt. Make the update
# manager initializer return before it is constructed. The replacement keeps
# the original byte length so the asar file offsets stay unchanged.

set -eu

asar=$1
old='if(t.L(o.app.getVersion())||t.r())return;'
new='if(!0)return;                            '

count=$(LC_ALL=C grep -aboF -- "${old}" "${asar}" | wc -l)
if [ "${count}" -ne 1 ]; then
	echo "expected one Kimi update initializer in ${asar}, found ${count}" >&2
	exit 1
fi

offset=$(LC_ALL=C grep -aboF -- "${old}" "${asar}" | cut -d: -f1)
printf '%s' "${new}" | dd of="${asar}" bs=1 seek="${offset}" conv=notrunc status=none
