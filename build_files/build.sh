#!/bin/bash

set -euo pipefail

### Install packages
## The shared tools and update policy come from fedora-iot-base. Only the
## appliance-specific packages are installed here.
##
## samba-winbind provides winbindd, which the Samba AD DC daemon starts itself
## on a DC. samba-winbind-modules provides libnss_winbind and pam_winbind.
dnf5 -y --refresh install \
    krb5-workstation \
    oddjob \
    oddjob-mkhomedir \
    samba-client \
    samba-dc \
    samba-winbind \
    samba-winbind-clients \
    samba-winbind-modules

### Domain admin logins
## Make NSS and PAM resolve and authenticate domain users through winbind. The
## winbind profile also adds pam_winbind to the system auth stack, and
## with-mkhomedir creates home directories on first login.
authselect select winbind with-mkhomedir with-silent-lastlog --force

## Restrict SSH/logins to members of the built-in Administrators group
## (S-1-5-32-544). On an AD DC this includes Domain Admins and the built-in
## Administrator, so ordinary domain users cannot log in to the DC.
##
## To restrict logins to Domain Admins only, replace this with the domain SID
## followed by -512 after provisioning. See the README.
cat > /etc/security/pam_winbind.conf <<'EOF'
[global]
require_membership_of = S-1-5-32-544
EOF

## Home directories for domain users are created by oddjobd.
systemctl enable oddjobd.service

### Services
## Do not enable samba.service or winbind.service in the image.
## - The domain is provisioned on the running machine, so samba.service would
##   fail until provisioning has run.
## - On an AD DC, do not start winbindd separately: the Samba AD daemon starts
##   its own winbindd instance. Enable and start samba.service after provisioning.
##
## firewalld and the bootc update timer (with its 04:00 maintenance window) are
## enabled by fedora-iot-base.

### Open the Samba AD DC ports in the default firewall zone
## The samba-dc firewalld service includes DNS, Kerberos, LDAP(S), kpasswd,
## SMB, the RPC endpoint mapper, dynamic RPC ports, and the Global Catalog.
## firewall-offline-cmd is used because systemd is not running during the image build.
firewall-offline-cmd --zone=public --add-service=samba-dc

### Clean up runtime state
## Package scriptlets, authselect, and systemctl --enable write into /var and
## /run. Those paths are populated at runtime, and leaving them behind makes
## `bootc container lint` complain and can bake package state into the image.
##
## /var/lib/samba must not be shipped: the AD database is created by
## `samba-tool domain provision` on the running machine and must persist there.
## system_files/usr/lib/tmpfiles.d/samba-dc.conf recreates the directory tree
## with the correct modes, ownership, and SELinux labels at boot.
rm -rf \
    /run/dnf \
    /run/krb5kdc \
    /run/samba \
    /var/cache/* \
    /var/lib/authselect \
    /var/lib/dnf \
    /var/lib/logrotate \
    /var/lib/samba \
    /var/kerberos/krb5kdc \
    /var/log/*

### Remove the packaged default smb.conf
## samba-common ships /etc/samba/smb.conf with "server role = auto".
## `samba-tool domain provision` refuses to run while that file exists, so
## remove it and let provisioning generate the real configuration.
rm -f /etc/samba/smb.conf

### Copy the contents of system_files/ of the git repo to /
## This runs after package installation so project files win over package defaults.
cp -avf /ctx/system_files/. /
