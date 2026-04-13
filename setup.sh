#!/bin/bash
# COP 3350 — Web & DNS Server Setup Script
# Supports: Ubuntu/Debian, RHEL/CentOS/Fedora

set -e

echo "====================================="
echo " COP 3350 Web & DNS Server Setup"
echo "====================================="

# Detect OS
if [ -f /etc/os-release ]; then
  . /etc/os-release
  OS=$ID
else
  echo "❌ Cannot detect OS. Exiting."
  exit 1
fi

echo "Detected OS: $OS"

# Set variables based on OS
case "$OS" in
  ubuntu|debian)
    PKG_MANAGER="apt"
    BIND_PKG="bind9 bind9utils"
    WEB_PKG="apache2"
    BIND_SERVICE="bind9"
    WEB_SERVICE="apache2"
    BIND_CONF_DIR="/etc/bind"
    WEB_CONF_DIR="/etc/apache2/sites-available"
    WEB_ROOT="/var/www/fgcuproject"
    ENABLE_SITE="a2ensite fgcuproject.conf"
    DISABLE_DEFAULT="a2dissite 000-default.conf"
    ;;
  rhel|centos|fedora|rocky|almalinux)
    PKG_MANAGER="dnf"
    BIND_PKG="bind bind-utils"
    WEB_PKG="httpd"
    BIND_SERVICE="named"
    WEB_SERVICE="httpd"
    BIND_CONF_DIR="/etc/named"
    WEB_CONF_DIR="/etc/httpd/conf.d"
    WEB_ROOT="/var/www/fgcuproject"
    ENABLE_SITE=""
    DISABLE_DEFAULT="rm -f /etc/httpd/conf.d/welcome.conf"
    ;;
  *)
    echo "❌ Unsupported OS: $OS"
    echo "Supported: Ubuntu, Debian, RHEL, CentOS, Fedora, Rocky, AlmaLinux"
    exit 1
    ;;
esac

# 1. Install packages
echo "[1/6] Installing BIND and Apache..."
$PKG_MANAGER install -y $BIND_PKG $WEB_PKG

# 2. Configure BIND zone files
echo "[2/6] Configuring BIND..."
mkdir -p $BIND_CONF_DIR/zones
cp dns/db.fgcuproject.local $BIND_CONF_DIR/zones/
cp dns/db.10.0.2 $BIND_CONF_DIR/zones/

# Add zones based on OS
if [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
  NAMED_LOCAL="/etc/bind/named.conf.local"
else
  NAMED_LOCAL="/etc/named.conf"
fi

if ! grep -q "fgcuproject.local" $NAMED_LOCAL; then
tee -a $NAMED_LOCAL <<BIND

zone "fgcuproject.local" {
    type master;
    file "$BIND_CONF_DIR/zones/db.fgcuproject.local";
};

zone "2.0.10.in-addr.arpa" {
    type master;
    file "$BIND_CONF_DIR/zones/db.10.0.2";
};
BIND
fi

systemctl restart $BIND_SERVICE
systemctl enable $BIND_SERVICE

# 3. Configure systemd-resolved (Ubuntu/Debian only)
if [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
  echo "[3/6] Configuring systemd-resolved..."
  mkdir -p /etc/systemd/resolved.conf.d
  tee /etc/systemd/resolved.conf.d/fgcuproject.conf <<RESOLVED
[Resolve]
DNS=127.0.0.1
Domains=fgcuproject.local
RESOLVED
  systemctl restart systemd-resolved
else
  echo "[3/6] Skipping systemd-resolved (not needed on $OS)..."
  # Point resolv.conf directly at BIND
  if ! grep -q "nameserver 127.0.0.1" /etc/resolv.conf; then
    sed -i '1s/^/nameserver 127.0.0.1\n/' /etc/resolv.conf
  fi
fi

# 4. Configure web server
echo "[4/6] Configuring web server..."
mkdir -p $WEB_ROOT
cp web/index.html $WEB_ROOT/

if [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
  cp apache/fgcuproject.conf $WEB_CONF_DIR/
  $DISABLE_DEFAULT 2>/dev/null || true
  $ENABLE_SITE
else
  # RHEL-style: drop vhost directly into conf.d
  cp apache/fgcuproject.conf $WEB_CONF_DIR/
  eval "$DISABLE_DEFAULT" 2>/dev/null || true
fi

systemctl restart $WEB_SERVICE
systemctl enable $WEB_SERVICE

# 5. Verify
echo "[5/6] Verifying..."
sleep 2

DNS_RESULT=$(dig @127.0.0.1 web.fgcuproject.local +short)
HTTP_RESULT=$(curl -s -o /dev/null -w "%{http_code}" http://web.fgcuproject.local)

echo ""
echo "====================================="
echo " Results"
echo "====================================="
echo "OS:          $OS"
echo "DNS lookup:  $DNS_RESULT"
echo "HTTP status: $HTTP_RESULT"

if [ "$DNS_RESULT" = "10.0.2.15" ] && [ "$HTTP_RESULT" = "200" ]; then
  echo ""
  echo "✅ Setup complete! Visit http://web.fgcuproject.local"
else
  echo ""
  echo "⚠️  Something needs attention. Check SETUP.md troubleshooting section."
fi
