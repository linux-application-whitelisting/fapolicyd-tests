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
CONF_FILE="/etc/fapolicyd/fapolicyd.conf"

rlJournalStart
  rlPhaseStartSetup && {
    rlRun "rlImport --all" || rlDie 'cannot continue'
    rlRun "rlCheckDependencies" || rlDie "cannot continue"
    rlRun "TmpDir=\$(mktemp -d)" 0 "Creating tmp directory"
    CleanupRegister "rlRun 'rm -r $TmpDir' 0 'Removing tmp directory'"
    CleanupRegister 'rlRun "popd"'
    rlRun "pushd $TmpDir"
    CleanupRegister 'rlRun "rlFileRestore"'
    rlRun "rlFileBackup $CONF_FILE"
    rlRun "sed -i '/^watch_fs =/ { /overlay/! s/$/,overlay/ }' $CONF_FILE" 0 "Adjust watch_fs configuration for image mode support"
    CleanupRegister "testUserCleanup"
    rlRun "testUserSetup"
    CleanupRegister 'rlRun "fapCleanup"'
    rlRun "fapSetup"
    CleanupRegister "rlRun 'fapServiceRestore'"
    rlRun "fapServiceStart"
  rlPhaseEnd; }

  rlPhaseStartTest 'root' && {
    rlRun -s "ldd /usr/bin/ls"
    rlAssertNotGrep '126' $rlRun_LOG
  rlPhaseEnd; }

  rlPhaseStartTest 'non-root' && {
    rlRun -s "su -c 'ldd /usr/bin/ls' - $testUser" 1-255
    # ldd must fail: either the shell reports the denied exec of the
    # linker and exits with 126, or, when the ld_so pattern is confirmed
    # against the live exe link, the linker runs and fails to open the
    # analyzed program, which ldd reports as not a dynamic executable.
    # A successful dependency listing must never appear.
    rlAssertGrep "126|not a dynamic executable|Operation not permitted" $rlRun_LOG -E
    rlAssertNotGrep "libc.so.6" $rlRun_LOG
  rlPhaseEnd; }

  rlPhaseStartCleanup && {
    CleanupDo
  rlPhaseEnd; }

    rlJournalPrintText
rlJournalEnd
