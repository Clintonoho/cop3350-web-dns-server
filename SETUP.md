# Setup Guide — COP 3350 Web & DNS Server

## Prerequisites
- Linux VM (Ubuntu 22.04 recommended, RHEL/CentOS/Fedora also supported)
- Sudo privileges
- Internet access (for package install)
- VirtualBox NAT network (VM IP: `10.0.2.15`)

---

## Quick Start (all supported distros)
```bash
git clone https://github.com/Clintonoho/cop3350-web-dns-server.git
cd cop3350-web-dns-server
chmod +x setup.sh
sudo ./setup.sh
```
The script auto-detects your OS and runs the right commands.

---

## Supported Operating Systems

| OS | Tested | Notes |
|---|---|---|
| Ubuntu 22.04 LTS | ✅ | Primary target |
| Debian 11/12 | ✅ | Same as Ubuntu |
| RHEL 9 / Rocky / AlmaLinux | ✅ | Uses `named` + `httpd` |
| CentOS Stream 9 | ✅ | Uses `named` + `httpd` |
| Fedora 38+ | ✅ | Uses `named` + `httpd` |
| macOS / Windows | ❌ | Use a Linux VM |

---

## What Gets Configured
- **BIND9/named** — authoritative DNS for `fgcuproject.local`
- **Apache2/httpd** — web server for `web.fgcuproject.local`
- **DNS resolver** — forwards `.local` zone queries to BIND
- **Domain:** `web.fgcuproject.local` → `10.0.2.15`

---

## Manual Setup — Ubuntu/Debian

### 1. Install packages
```bash
sudo apt update
sudo apt install -y bind9 bind9utils apache2
```

### 2. Configure BIND9
```bash
sudo mkdir -p /etc/bind/zones
sudo cp dns/db.fgcuproject.local /etc/bind/zones/
sudo cp dns/db.10.0.2 /etc/bind/zones/

sudo tee -a /etc/bind/named.conf.local <<BIND
zone "fgcuproject.local" {
    type master;
    file "/etc/bind/zones/db.fgcuproject.local";
};
zone "2.0.10.in-addr.arpa" {
    type master;
    file "/etc/bind/zones/db.10.0.2";
};
BIND

sudo systemctl restart bind9
sudo systemctl enable bind9
```

### 3. Configure systemd-resolved
```bash
sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee /etc/systemd/resolved.conf.d/fgcuproject.conf <<RESOLVED
[Resolve]
DNS=127.0.0.1
Domains=fgcuproject.local
RESOLVED
sudo systemctl restart systemd-resolved
```

### 4. Configure Apache2
```bash
sudo mkdir -p /var/www/fgcuproject
sudo cp web/index.html /var/www/fgcuproject/
sudo cp apache/fgcuproject.conf /etc/apache2/sites-available/
sudo a2dissite 000-default.conf
sudo a2ensite fgcuproject.conf
sudo systemctl restart apache2
sudo systemctl enable apache2
```

---

## Manual Setup — RHEL / CentOS / Fedora / Rocky / AlmaLinux

### 1. Install packages
```bash
sudo dnf install -y bind bind-utils httpd
```

### 2. Configure BIND (named)
```bash
sudo mkdir -p /etc/named/zones
sudo cp dns/db.fgcuproject.local /etc/named/zones/
sudo cp dns/db.10.0.2 /etc/named/zones/

# Add zones to /etc/named.conf
sudo tee -a /etc/named.conf <<BIND
zone "fgcuproject.local" {
    type master;
    file "/etc/named/zones/db.fgcuproject.local";
};
zone "2.0.10.in-addr.arpa" {
    type master;
    file "/etc/named/zones/db.10.0.2";
};
BIND

sudo systemctl restart named
sudo systemctl enable named
```

### 3. Configure DNS resolver
```bash
# Add BIND as first nameserver
sudo sed -i '1s/^/nameserver 127.0.0.1\n/' /etc/resolv.conf
```

### 4. Configure httpd
```bash
sudo mkdir -p /var/www/fgcuproject
sudo cp web/index.html /var/www/fgcuproject/
sudo cp apache/fgcuproject.conf /etc/httpd/conf.d/
sudo rm -f /etc/httpd/conf.d/welcome.conf
sudo systemctl restart httpd
sudo systemctl enable httpd
```

### 5. Open firewall ports (RHEL only)
```bash
sudo firewall-cmd --permanent --add-service=dns
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --reload
```

---

## Verify (all distros)
```bash
# DNS forward lookup
dig @127.0.0.1 web.fgcuproject.local

# DNS reverse lookup
dig @127.0.0.1 -x 10.0.2.15

# HTTP check (should return 200)
curl -s -o /dev/null -w "%{http_code}" http://web.fgcuproject.local

# Services
systemctl status bind9 2>/dev/null || systemctl status named
systemctl status apache2 2>/dev/null || systemctl status httpd
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `curl` returns `000` | Restart systemd-resolved (Ubuntu) or check `/etc/resolv.conf` (RHEL) |
| `dig` returns SERVFAIL | Run `sudo named-checkzone fgcuproject.local /etc/bind/zones/db.fgcuproject.local` |
| Apache default page shows | Run `sudo a2dissite 000-default.conf && sudo systemctl reload apache2` |
| BIND/named won't start | Run `sudo named-checkconf` to find syntax errors |
| Port 53 already in use | Run `sudo systemctl stop systemd-resolved` then restart BIND |
| RHEL: HTTP 403 | Check SELinux: `sudo chcon -R -t httpd_sys_content_t /var/www/fgcuproject` |

---

## Network Note
Designed for a **NAT-only VirtualBox VM** (IP: `10.0.2.15`).
If your IP differs, update the A record and PTR record in the zone files then restart BIND.
