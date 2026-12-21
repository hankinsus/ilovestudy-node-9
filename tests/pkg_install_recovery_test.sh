#!/usr/bin/env bash
# V1.1.20：软件源安装失败自动恢复、损坏 nginx.list、系统识别、RHEL/SELinux。
set -e
cd "$(dirname "$0")/.."
fail() { echo "FAIL $*"; exit 1; }

extract_fn() {
    awk -v fn="$1" '
        $0 ~ "^" fn "\\(\\) \\{" { p=1 }
        p { print }
        p && $0 == "}" { exit }
    ' install.sh
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echoType='echo -e'
{
    extract_fn echoContent
    extract_fn jiuheyiOsReleaseValue
    extract_fn jiuheyiReadOsMeta
    extract_fn jiuheyiDistroIsEol
    extract_fn jiuheyiSetupPkgEnv
    extract_fn jiuheyiAptLogFile
    extract_fn jiuheyiAptHas
    extract_fn jiuheyiFillAptArgs
    extract_fn jiuheyiSleepRetry
    extract_fn jiuheyiRepairDpkg
    extract_fn jiuheyiSyncClock
    extract_fn jiuheyiRewriteFileMirrors
    extract_fn jiuheyiSwitchEolMirrors
    extract_fn jiuheyiHandleAptFailure
    extract_fn jiuheyiQuarantineBrokenNginxList
    extract_fn jiuheyiAptUpdate
    extract_fn jiuheyiAptInstall
    extract_fn jiuheyiYumCmd
    extract_fn jiuheyiCentos7Vault
    extract_fn jiuheyiYumInstall
    extract_fn jiuheyiVerifyKeyCommands
    extract_fn checkCentosSELinux
    extract_fn checkSystem
    extract_fn jiuheyiInstallDeps
} >"$work/fns.sh"
# shellcheck disable=SC1091
source "$work/fns.sh"

export JIUHEYI_APT_RETRY_SLEEP=0
export JIUHEYI_APT_LOG="$work/apt.log"
export JIUHEYI_APT_CONF="$work/apt.conf"
export JIUHEYI_YUM_LOG="$work/yum.log"
export JIUHEYI_YUM_REPOS_DIR="$work/yum.repos.d"
export JIUHEYI_APT_SOURCES_LIST="$work/sources.list"
export JIUHEYI_APT_SOURCES_DIR="$work/sources.list.d"
export JIUHEYI_NGINX_LIST="$work/sources.list.d/nginx.list"
export JIUHEYI_SELINUX_CONFIG="$work/selinux.config"
export JIUHEYI_ISSUE_FILE="$work/issue"
export JIUHEYI_PROC_VERSION_FILE="$work/proc_version"
export JIUHEYI_CENTOS_RELEASE_FILE="$work/centos-release"
mkdir -p "$work/sources.list.d" "$work/yum.repos.d" "$work/bin"
printf 'Linux test\n' >"$work/issue"
printf 'Linux version test\n' >"$work/proc_version"

reset_apt_flags() {
    unset JIUHEYI_APT_FORCE_IPV4 JIUHEYI_APT_ALLOW_RELEASEINFO JIUHEYI_APT_CHECK_VALID_UNTIL
    : >"$work/apt.cmds"
    : >"$JIUHEYI_APT_LOG"
}

# --- OS detection ---
cat >"$work/os-debian" <<'EOF'
ID=debian
VERSION_ID="12"
VERSION_CODENAME=bookworm
EOF
cat >"$work/os-ubuntu" <<'EOF'
ID=ubuntu
ID_LIKE=debian
VERSION_ID="24.04"
VERSION_CODENAME=noble
EOF
cat >"$work/os-rocky" <<'EOF'
ID=rocky
ID_LIKE="rhel centos fedora"
VERSION_ID="9.4"
EOF
cat >"$work/os-alma" <<'EOF'
ID=almalinux
ID_LIKE="rhel centos fedora"
VERSION_ID="9.5"
EOF
cat >"$work/os-rhel" <<'EOF'
ID=rhel
ID_LIKE="fedora"
VERSION_ID="9.4"
EOF
cat >"$work/os-buster" <<'EOF'
ID=debian
VERSION_ID="10"
VERSION_CODENAME=buster
EOF

JIUHEYI_OS_RELEASE_FILE="$work/os-debian" checkSystem
[[ "$release" == "debian" ]] || fail "debian os-release detected as $release"
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu" checkSystem
[[ "$release" == "ubuntu" ]] || fail "ubuntu os-release detected as $release"
getenforce() { echo Disabled; }
JIUHEYI_OS_RELEASE_FILE="$work/os-rocky" checkSystem
[[ "$release" == "centos" && "$centosVersion" == "9" ]] || fail "rocky detect release=$release ver=$centosVersion"
JIUHEYI_OS_RELEASE_FILE="$work/os-alma" checkSystem
[[ "$release" == "centos" && "$centosVersion" == "9" ]] || fail "alma detect release=$release ver=$centosVersion"
JIUHEYI_OS_RELEASE_FILE="$work/os-rhel" checkSystem
[[ "$release" == "centos" && "$centosVersion" == "9" ]] || fail "rhel detect release=$release ver=$centosVersion"

# Debian 识别不再依赖把 ID=debian 写进 /etc/issue
printf 'ID=debian\n' >"$work/issue-wrong"
JIUHEYI_ISSUE_FILE="$work/issue-wrong" JIUHEYI_OS_RELEASE_FILE="$work/os-debian" checkSystem
[[ "$release" == "debian" ]] || fail "debian should come from os-release, got $release"
printf 'Linux test\n' >"$work/issue"

# Ubuntu 内核 /proc/version 里的 gcc (Debian ...) 不能把系统判成 Debian
printf 'Ubuntu 24.04.5 LTS\n' >"$work/issue"
printf 'Linux version 6.12.120+ (gcc (Debian 12.2.0-14+deb12u1) 12.2.0, GNU ld (GNU Binutils for Debian) 2.40)\n' >"$work/proc_version"
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu" checkSystem
[[ "$release" == "ubuntu" ]] || fail "ubuntu misdetected as $release because of Debian compiler string"
printf 'Linux test\n' >"$work/issue"
printf 'Linux version test\n' >"$work/proc_version"

# --- EOL 判断 ---
JIUHEYI_OS_RELEASE_FILE="$work/os-buster"
jiuheyiReadOsMeta
jiuheyiDistroIsEol || fail "debian 10 should be EOL"
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
jiuheyiReadOsMeta
! jiuheyiDistroIsEol || fail "ubuntu 24.04 should not be EOL"
JIUHEYI_OS_RELEASE_FILE="$work/os-debian"
jiuheyiReadOsMeta
! jiuheyiDistroIsEol || fail "debian 12 should not be EOL"

# --- mock apt/dpkg ---
dpkg() { printf 'dpkg %s\n' "$*" >>"$work/apt.cmds"; return 0; }
MOCK_APT_MODE=ok
apt-get() {
    printf 'apt-get %s\n' "$*" >>"$work/apt.cmds"
    local joined="$*"
    if [[ "$joined" == *"-f install"* ]]; then
        return 0
    fi
    case "$MOCK_APT_MODE" in
    lock)
        if [[ ! -f "$work/lock.once" ]]; then
            touch "$work/lock.once"
            echo "E: Could not get lock /var/lib/dpkg/lock-frontend" >&2
            echo "E: Unable to acquire the dpkg frontend lock" >&2
            return 100
        fi
        return 0
        ;;
    releaseinfo)
        if [[ "$joined" != *"--allow-releaseinfo-change"* ]]; then
            echo "E: Repository changed its 'Suite' value from 'stable' to 'oldstable'" >&2
            return 100
        fi
        return 0
        ;;
    stale)
        if [[ "$joined" == *" update"* && ! -f "$work/stale.once" ]]; then
            touch "$work/stale.once"
            echo "E: Failed to fetch http://deb.debian.org/debian/dists/bookworm/InRelease  404  Not Found" >&2
            echo "E: Some index files failed to download" >&2
            return 100
        fi
        if [[ "$joined" == *" install "* && ! -f "$work/stale.once" ]]; then
            echo "E: Unable to locate package curl" >&2
            return 100
        fi
        return 0
        ;;
    ipv4)
        if [[ "$joined" != *"Acquire::ForceIPv4=true"* ]]; then
            echo "E: Failed to fetch http://archive.ubuntu.com/ubuntu/dists/noble/InRelease  Network is unreachable" >&2
            return 100
        fi
        return 0
        ;;
    clock)
        if [[ ! -f "$work/clock.once" ]]; then
            touch "$work/clock.once"
            echo "E: Release file for http://archive.ubuntu.com/ubuntu/dists/noble/InRelease is not valid yet" >&2
            return 100
        fi
        return 0
        ;;
    eol)
        if grep -q 'archive.debian.org' "$JIUHEYI_APT_SOURCES_LIST"; then
            return 0
        fi
        echo "E: Failed to fetch http://deb.debian.org/debian/dists/buster/InRelease  404  Not Found" >&2
        return 100
        ;;
    nginx)
        if [[ -f "$JIUHEYI_NGINX_LIST" ]]; then
            echo "E: The repository 'http://nginx.org/packages/mainline/ubuntu focal nginx Release' does not have a Release file." >&2
            return 100
        fi
        return 0
        ;;
    *)
        return 0
        ;;
    esac
}
timedatectl() { printf 'timedatectl %s\n' "$*" >>"$work/apt.cmds"; return 0; }

# lock retry
reset_apt_flags
rm -f "$work/lock.once"
MOCK_APT_MODE=lock
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
jiuheyiAptUpdate || fail "lock retry should succeed"
grep -q 'Could not get lock\|Unable to acquire' "$work/apt.cmds" && true
[[ -f "$work/lock.once" ]] || fail "lock path not exercised"
grep -q 'DPkg::Lock::Timeout=180' "$work/apt.cmds" || fail "lock timeout option missing"

# releaseinfo-change
reset_apt_flags
MOCK_APT_MODE=releaseinfo
jiuheyiAptUpdate || fail "releaseinfo retry should succeed"
grep -q -- '--allow-releaseinfo-change' "$work/apt.cmds" || fail "releaseinfo flag not used"

# stale index / 404 retry, supported distro must not switch mirrors
reset_apt_flags
rm -f "$work/stale.once"
MOCK_APT_MODE=stale
printf 'deb http://archive.ubuntu.com/ubuntu noble main\n' >"$JIUHEYI_APT_SOURCES_LIST"
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
jiuheyiReadOsMeta
release=ubuntu
jiuheyiAptUpdate || fail "stale index retry should succeed"
grep -q 'archive.ubuntu.com' "$JIUHEYI_APT_SOURCES_LIST" || fail "supported ubuntu mirrors should stay"
! grep -q 'old-releases.ubuntu.com' "$JIUHEYI_APT_SOURCES_LIST" || fail "supported ubuntu switched to old-releases"

# IPv4 fallback
reset_apt_flags
MOCK_APT_MODE=ipv4
jiuheyiAptUpdate || fail "ipv4 fallback should succeed"
grep -q 'Acquire::ForceIPv4=true' "$work/apt.cmds" || fail "ForceIPv4 not used"

# clock skew
reset_apt_flags
rm -f "$work/clock.once"
MOCK_APT_MODE=clock
jiuheyiAptUpdate || fail "clock skew retry should succeed"
grep -q 'timedatectl set-ntp true' "$work/apt.cmds" || fail "ntp sync not attempted"

# EOL debian 10 switches archive mirrors
reset_apt_flags
MOCK_APT_MODE=eol
printf 'deb http://deb.debian.org/debian buster main\n' >"$JIUHEYI_APT_SOURCES_LIST"
JIUHEYI_OS_RELEASE_FILE="$work/os-buster"
jiuheyiReadOsMeta
release=debian
jiuheyiAptUpdate || fail "eol archive switch should succeed"
grep -q 'archive.debian.org' "$JIUHEYI_APT_SOURCES_LIST" || fail "debian 10 did not switch to archive.debian.org"
[[ "${JIUHEYI_APT_CHECK_VALID_UNTIL}" == "0" ]] || fail "Check-Valid-Until not disabled for EOL"

# broken nginx.list with unsupported codename
reset_apt_flags
MOCK_APT_MODE=ok
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
printf 'deb http://nginx.org/packages/mainline/ubuntu focal nginx\n' >"$JIUHEYI_NGINX_LIST"
jiuheyiQuarantineBrokenNginxList
[[ ! -f "$JIUHEYI_NGINX_LIST" ]] || fail "mismatched nginx.list was not quarantined"
[[ -f "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled" ]] || fail "quarantined nginx.list missing"

# official nginx.org signed-by format with matching codename must stay
reset_apt_flags
MOCK_APT_MODE=ok
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
rm -f "$JIUHEYI_NGINX_LIST" "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled"
printf 'deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] http://nginx.org/packages/ubuntu noble nginx\n' >"$JIUHEYI_NGINX_LIST"
jiuheyiQuarantineBrokenNginxList
[[ -f "$JIUHEYI_NGINX_LIST" ]] || fail "matching signed-by nginx.list was quarantined"
[[ ! -f "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled" ]] || fail "matching signed-by nginx.list created .jiuheyi-disabled"
grep -q 'noble' "$JIUHEYI_NGINX_LIST" || fail "matching signed-by nginx.list content changed"

# official nginx.org signed-by format with mismatched codename must be quarantined
reset_apt_flags
MOCK_APT_MODE=ok
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
rm -f "$JIUHEYI_NGINX_LIST" "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled"
printf 'deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] http://nginx.org/packages/ubuntu focal nginx\n' >"$JIUHEYI_NGINX_LIST"
jiuheyiQuarantineBrokenNginxList
[[ ! -f "$JIUHEYI_NGINX_LIST" ]] || fail "mismatched signed-by nginx.list was not quarantined"
[[ -f "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled" ]] || fail "quarantined signed-by nginx.list missing"

# broken nginx.list that makes apt-get update fail
reset_apt_flags
MOCK_APT_MODE=nginx
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
rm -f "${JIUHEYI_NGINX_LIST}.jiuheyi-disabled"
printf 'deb http://nginx.org/packages/mainline/ubuntu noble nginx\n' >"$JIUHEYI_NGINX_LIST"
jiuheyiQuarantineBrokenNginxList
[[ ! -f "$JIUHEYI_NGINX_LIST" ]] || fail "failing nginx.list was not quarantined"

# install recovery after locate failure
reset_apt_flags
rm -f "$work/stale.once"
MOCK_APT_MODE=stale
JIUHEYI_OS_RELEASE_FILE="$work/os-ubuntu"
jiuheyiAptInstall curl || fail "apt install recovery should succeed"
grep -q 'install -y curl' "$work/apt.cmds" || fail "install command missing"

# one-click deps include gnupg2/binutils and do not upgrade
reset_apt_flags
MOCK_APT_MODE=ok
release=ubuntu
jiuheyiInstallDeps || fail "one-click deps failed"
grep -q 'gnupg2' "$work/apt.cmds" || fail "gnupg2 not installed"
grep -q 'binutils' "$work/apt.cmds" || fail "binutils not installed"
! grep -Eq 'upgrade|dist-upgrade' "$work/apt.cmds" || fail "one-click deps ran a system upgrade"
jiuheyiVerifyKeyCommands || fail "key commands not runnable"

# --- SELinux ---
selinux_state=Enforcing
getenforce() { echo "$selinux_state"; }
setenforce() { printf 'setenforce %s\n' "$*" >>"$work/selinux.cmds"; selinux_state=Permissive; }
printf 'SELINUX=enforcing\nSELINUXTYPE=targeted\n' >"$JIUHEYI_SELINUX_CONFIG"
checkCentosSELinux
grep -q 'SELINUX=permissive' "$JIUHEYI_SELINUX_CONFIG" || fail "selinux config not set to permissive"
grep -q 'setenforce 0' "$work/selinux.cmds" || fail "setenforce 0 not called"

# --- RHEL / CentOS 7 vault ---
dnf() {
    printf 'dnf %s\n' "$*" >>"$work/yum.cmds"
    if [[ "$*" == *"makecache"* && ! -f "$work/vault.once" ]]; then
        touch "$work/vault.once"
        echo "Cannot find a valid baseurl for repo: base" >&2
        return 1
    fi
    if [[ "$*" == *"-y install"* ]]; then
        if grep -q 'vault.centos.org' "$JIUHEYI_YUM_REPOS_DIR"/CentOS-*.repo 2>/dev/null || [[ -f "$JIUHEYI_YUM_REPOS_DIR/CentOS-Vault.repo" ]]; then
            return 0
        fi
        echo "All mirrors were tried" >&2
        return 1
    fi
    return 0
}
cat >"$JIUHEYI_YUM_REPOS_DIR/CentOS-Base.repo" <<'EOF'
[base]
mirrorlist=http://mirrorlist.centos.org/?release=7
#baseurl=http://mirror.centos.org/centos/$releasever/os/$basearch/
EOF
: >"$work/yum.cmds"
rm -f "$work/vault.once"
centosVersion=7
distroVersionId=7
jiuheyiYumInstall wget || fail "centos 7 vault retry should succeed"
grep -q 'vault.centos.org' "$JIUHEYI_YUM_REPOS_DIR/CentOS-Base.repo" || fail "centos 7 repo not switched to vault"

# script-level guards
! grep -q 'pgrep -f apt | xargs kill -9' install.sh || fail "unsafe apt kill still present"
grep -q 'XRAY_PINNED_VERSION="v26.3.27"' install.sh || fail "xray pin changed"
grep -q '不执行 apt-get upgrade / dist-upgrade' install.sh || fail "one-click upgrade guard missing"
grep -q 'jiuheyiAptInstall wget curl unzip' install.sh || fail "one-click apt helper missing"

echo PASS pkg_install_recovery
