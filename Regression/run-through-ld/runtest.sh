#!/bin/bash
# vim: dict=/usr/share/beakerlib/dictionary.vim cpt=.,w,b,u,t,i,k
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#
#   Author: Dalibor Pospisil <dapospis@redhat.com>
#
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#
#   Copyright (c) 2022 Red Hat, Inc. All rights reserved.
#
#   This copyrighted material is made available to anyone wishing
#   to use, modify, copy, or redistribute it subject to the terms
#   and conditions of the GNU General Public License version 2.
#
#   This program is distributed in the hope that it will be
#   useful, but WITHOUT ANY WARRANTY; without even the implied
#   warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR
#   PURPOSE. See the GNU General Public License for more details.
#
#   You should have received a copy of the GNU General Public
#   License along with this program; if not, write to the Free
#   Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
#   Boston, MA 02110-1301, USA.
#
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Include Beaker environment
. /usr/share/beakerlib/beakerlib.sh || exit 1

PACKAGE="fapolicyd"
TEST_LS=/var/tmp/ls2
CONF_FILE="/etc/fapolicyd/fapolicyd.conf"

rlJournalStart
  rlPhaseStartSetup && {
    rlRun "rlImport --all" || rlDie 'cannot continue'
    rlRun "rlCheckDependencies" || rlDie "cannot continue"
    rlRun "TmpDir=\$(mktemp -d)" 0 "Creating tmp directory"
    CleanupRegister "rlRun 'rm -r $TmpDir' 0 'Removing tmp directory'"
    CleanupRegister 'rlRun "popd"'
    rlRun "pushd $TmpDir"
    CleanupRegister "testUserCleanup"
    rlRun "testUserSetup"
    CleanupRegister 'rlRun "fapCleanup"'
    rlRun "fapSetup"
    CleanupRegister 'rlRun "rlFileRestore"'
    rlRun "rlFileBackup --clean $TEST_LS"
    rlRun "cp /usr/bin/ls $TEST_LS"
    rlFileBackup $CONF_FILE
    rlRun "sed -i '/^watch_fs =/ { /overlay/! s/$/,overlay/ }' $CONF_FILE" 0 "Adjust watch_fs configuration for image mode support"
    CleanupRegister "rlRun 'fapServiceRestore'"
    rlRun "fapServiceStart"
  rlPhaseEnd; }

  rlPhaseStartTest "check rules expansion" && {
    rlRun "grep -R 'path= ' /usr/share/fapolicyd" 1-255
    if rlTestVersion "$(rpm -q --qf '%{version}' fapolicyd)" '<' '2.0.2'; then
      ld=$(realpath -e $(readelf -e /usr/bin/bash | grep interpreter | grep -o '\s\S*/lib[^ ]*ld[^ ]*\.so[^] ]*'))
      rlRun "grep -R 'path=${ld}' /usr/share/fapolicyd" 0 "rules contain the expanded runtime linker path"
    fi
  rlPhaseEnd; }

  rlPhaseStartTest "direct execution" && {
    rlRun "su -c '/usr/bin/ls -la' - $testUser"
    rlRun "su -c '$TEST_LS -la' - $testUser" 126
  rlPhaseEnd; }

  rlPhaseStartTest "ld_so execution" && {
    ld_so=`readelf -e /usr/bin/bash | grep interpreter | sed 's/.$//' | rev | cut -d " " -f 1 | rev`
    # Directly invoking the runtime linker to run a program must be denied.
    # Where the denial surfaces depends on the fapolicyd version: either at
    # the exec of the linker itself, so the shell reports EACCES and exits
    # 126, or, when the ld_so pattern is confirmed against the live exe
    # link, at the linker's first open of the program it loads, so the
    # linker reports the failed open and exits 127.  Either way the
    # program must not run and must not produce a listing.
    rlRun -s "su -c '$ld_so /usr/bin/ls -la' - $testUser" "126 127"
    rlAssertGrep "Operation not permitted" $rlRun_LOG
    rlAssertNotGrep "^total" $rlRun_LOG
    rlRun -s "su -c '$ld_so $TEST_LS -la' - $testUser" "126 127"
    rlAssertGrep "Operation not permitted" $rlRun_LOG
    rlAssertNotGrep "^total" $rlRun_LOG
  rlPhaseEnd; }

  rlPhaseStartCleanup && {
    CleanupDo
  rlPhaseEnd; }

    rlJournalPrintText
rlJournalEnd
