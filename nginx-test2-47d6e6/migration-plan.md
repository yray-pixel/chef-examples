# MIGRATION FROM CHEF TO ANSIBLE

**Executive Summary**
The repository contains three Chef cookbooks that provision a multi‑site Nginx reverse‑proxy, caching services (Memcached & Redis) and a FastAPI tutorial application backed by PostgreSQL.  All infrastructure is defined for Linux VMs (Ubuntu/CentOS) and is provisioned via Vagrant/libvirt.  Migration to Ansible will involve converting each cookbook into a role/playbook, mapping Chef resources to Ansible modules, and handling external cookbook dependencies (nginx, memcached, redisio).  The effort is moderate – roughly 2‑3 weeks for a small team, with low‑risk components (caching) tackled first and higher‑complexity components (FastAPI app with systemd, SSL certificates) addressed later.

## Module Migration Plan

This repository contains **Chef** cookbooks that need individual migration planning:

### MODULE INVENTORY

- **cache**:
  - **Description**: Configures caching services – installs Memcached, sets up Redis with authentication, creates Redis log directory, and patches Redis config via a ruby block.
  - **Path**: `cookbooks/cache`
  - **Technology**: Chef cookbook
  - **Key Features**:
    - Memcached installation (via external cookbook `memcached`)
    - Redis installation and configuration (`redisio` cookbook)
    - Secure Redis password (`redis_secure_password_123` hard‑coded)
    - Custom configuration fixes via `ruby_block`

- **fastapi-tutorial**:
  - **Description**: Deploys a FastAPI tutorial application. Installs Python, Git, PostgreSQL client libraries, clones the tutorial source, creates a virtual environment, installs dependencies, creates a PostgreSQL DB and user, writes an `.env` file, and registers a systemd service.
  - **Path**: `cookbooks/fastapi-tutorial`
  - **Technology**: Chef cookbook
  - **Key Features**:
    - Package installation (`python3`, `postgresql`, etc.)
    - Git checkout of tutorial repo
    - Python virtualenv and `pip install -r requirements.txt`
    - PostgreSQL user/database creation with hard‑coded password `fastapi_password`
    - Systemd service `fastapi-tutorial.service`
    - Environment file with DB connection string

- **nginx-multisite**:
  - **Description**: Sets up Nginx with multiple SSL‑enabled sub‑domains, adds security hardening (Fail2Ban, UFW, SSH hardening), generates self‑signed certificates for each site, and configures site‑specific virtual host files.
  - **Path**: `cookbooks/nginx-multisite`
  - **Technology**: Chef cookbook
  - **Key Features**:
    - Nginx package installation and templated `nginx.conf`
    - Fail2Ban and UFW firewall configuration
    - Sysctl hardening (`99-security.conf`)
    - SSH root login disable & password auth removal (driven by node attributes)
    - Self‑signed SSL certificate generation per site
    - Site template (`site.conf.erb`) and symlink management
    - Multi‑site definitions driven by node attributes (`node['nginx']['sites']`)

**CRITICAL PATH VERIFICATION:** All listed modules are present in the repository tree and have been inspected via their `metadata.rb` and primary recipe files.

### Infrastructure Files

- **Berksfile** – Declares external cookbook dependencies (`nginx`, `memcached`, `redisio`).  Migration will require replacing these with Ansible Galaxy roles or native Ansible modules.
- **Vagrantfile** – Defines VM box (`generic/fedora42`), libvirt provider settings, network interfaces, and provisioner script.  Ansible can be used as the Vagrant provisioner directly, eliminating the shell script.
- **solo.rb** / **solo.json** – Chef Solo configuration and node attributes (run list, Nginx site definitions, security flags).  These attribute hashes will be translated into Ansible inventory/group_vars or role defaults.
- **vagrant-provision.sh** – Bash script that installs Chef, Berkshelf, resolves dependencies, and runs `chef-solo`.  In Ansible migration, this script will be replaced by a straightforward `ansible-playbook` command.

## Target Details

- **Operating System**: Cookbooks declare support for Ubuntu ≥ 18.04 and CentOS ≥ 7.  The Vagrant box is Fedora 42, and the provision script uses `apt-get`, indicating a Debian/Ubuntu base.  For migration we recommend targeting **Ubuntu 22.04 LTS** (or the chosen Fedora base) and standardizing on a single OS family.
- **Virtual Machine Technology**: Libvirt/KVM provider is used in the Vagrantfile (`config.vm.provider "libvirt"`).  No cloud‑specific tooling is present.
- **Cloud Platform**: Not specified – the environment is purely local Vagrant/Lab.

## Migration Approach

### Key Dependencies to Address
- **nginx (Chef cookbook)** → Ansible `geerlingguy.nginx` role or native `ansible.builtin.package` + `template` module.
- **memcached** → Ansible `geerlingguy.memcached` role or `ansible.builtin.apt`/`yum` + `service`.
- **redisio** → Ansible `geerlingguy.redis` role or native modules.
- **Git** → `ansible.builtin.git`.
- **Systemd services** → `ansible.builtin.systemd`.
- **UFW** → `ansible.posix.ufw` module.
- **Fail2Ban** → `ansible.builtin.package` + template for jail config.
- **SSL certificate generation** → `community.crypto.openssl_certificate` module.

### Security Considerations
- **Hard‑coded passwords** (`redis_secure_password_123`, `fastapi_password`).  These must be moved to Ansible Vault or a secret manager; avoid storing them in plain text.
- **Self‑signed certificates** – acceptable for development but should be replaced with proper TLS certs in production.  Use Ansible Vault to protect private keys if they become persistent.
- **SSH hardening** – the recipe modifies `sshd_config`; replicate with Ansible `lineinfile` or `ansible.posix.authorized_key` for key‑based login.
- **Firewall rules (UFW)** – ensure idempotent state management via the `ufw` module.
- **File permissions** – replicate `mode`, `owner`, `group` attributes using Ansible `file` module.

### Technical Challenges
1. **Ruby‑block config patches** – Direct translation is not needed; Ansible can template the final Redis config or use `lineinfile`/`replace` modules to achieve the same result.
2. **Dynamic site generation** – The Nginx cookbook iterates over a hash of sites.  In Ansible, this will be expressed with a `with_dict` loop or `loop` over a `sites` variable defined in group_vars.
3. **Systemd service file templating** – Straightforward with Ansible `template` and `systemd` modules, but ensure `notify` semantics (reload daemon) are reproduced.
4. **Mixed OS support** – Recipes use `apt-get` in the provision script; Ansible playbooks must include OS‑specific package manager handling (`apt` vs `dnf`).
5. **Berkshelf dependency resolution** – Need to map Chef cookbook versions to Ansible Galaxy versions; may require custom role development for features not covered by existing roles.

### Migration Order
1. **Cache** – Low risk, limited external interaction, clear one‑to‑one mapping to existing Ansible roles (`memcached`, `redis`).
2. **Nginx‑multisite (core Nginx)** – Moderate complexity; migrate Nginx installation, firewall, and fail2ban first, then add site templating and SSL generation.
3. **FastAPI‑tutorial** – Highest complexity due to application code checkout, virtualenv, database setup, and systemd service; migrate after the underlying platform (NGINX, caching, DB) is stable.

### Assumptions
- The target environment will be a Linux VM (Ubuntu 22.04) managed solely by Ansible; Chef will be fully decommissioned.
- External cookbook functionality can be replaced by Ansible Galaxy roles of comparable maturity.
- Hard‑coded secrets observed in the cookbooks are representative of all credential handling; no additional hidden secrets exist elsewhere.
- The Vagrant/libvirt environment is a development sandbox; production deployment will follow similar OS and service choices.
- All node attributes defined in `solo.json` are exhaustive for the current configuration.
- No Windows or PowerShell components are present; the repo is pure Chef.

---

*Prepared by the Migration Planning Agent.*