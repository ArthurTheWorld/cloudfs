#!/usr/bin/env bash
# Starts a throwaway, loopback-only sshd that accepts password logins, for the
# password tests of test/test_sftp_suite.py.  Password authentication needs an
# sshd running as root, so this script needs root (sudo in CI).  It creates a
# dedicated user with a random password and prints the two variables the suite
# reads, CLOUDFS_SFTP_PASSWORD_URL and CLOUDFS_SFTP_PASSWORD, as KEY=value
# lines (the CI job masks the password and appends them to $GITHUB_ENV).
#
# Meant for disposable machines (CI runners, containers): it adds a user.
set -euo pipefail

USER_NAME=cfs_sftp_pw
PORT=${CLOUDFS_SFTP_PASSWORD_PORT:-2223}
DIR=$(mktemp -d /tmp/cloudfs-sftp-pw-XXXXXX)
PASSWORD=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')

id "$USER_NAME" >/dev/null 2>&1 || useradd -m -s /bin/bash "$USER_NAME"
echo "$USER_NAME:$PASSWORD" | chpasswd

DATA=/home/$USER_NAME/data
mkdir -p "$DATA"
printf 'x\n1\n2\n' > "$DATA/t.csv"
chown -R "$USER_NAME:$USER_NAME" "/home/$USER_NAME"

ssh-keygen -q -t ed25519 -N "" -f "$DIR/host_ed25519"
mkdir -p /run/sshd
cat > "$DIR/sshd_config" <<EOF
ListenAddress 127.0.0.1
Port $PORT
HostKey $DIR/host_ed25519
PidFile $DIR/sshd.pid
PasswordAuthentication yes
KbdInteractiveAuthentication no
PubkeyAuthentication no
UsePAM no
AllowUsers $USER_NAME
Subsystem sftp internal-sftp
LogLevel ERROR
EOF
"$(command -v sshd || echo /usr/sbin/sshd)" -f "$DIR/sshd_config"

for _ in $(seq 1 50); do
    (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && break
    sleep 0.1
done

echo "CLOUDFS_SFTP_PASSWORD_URL=sftp://$USER_NAME@127.0.0.1:$PORT$DATA/t.csv"
echo "CLOUDFS_SFTP_PASSWORD=$PASSWORD"
