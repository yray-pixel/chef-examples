# MIGRATION FROM CHEF TO ANSIBLE

**Executive Summary**

The source repository is a Chef Solo‑based automation stack that provisions a multi‑site Nginx reverse‑proxy, a caching layer (Memcached + Redis) and a FastAPI tutorial application backed by PostgreSQL. The codebase consists of three distinct cookbooks, each with clear responsibilities and a modest set of external cookbook dependencies managed via a `Berksfile`. Migration to Ansible is tractable: the overall effort is estimated at **2‑3 weeks** for a small team (1‑2 engineers), with the majority of work focused on translating Chef resources into Ansible modules, externalizing credentials, and replicating the current Vagrant‑based test environment.

---

## Module Migration Plan

This repository contains **Chef** cookbooks that need individual migration planning. All modules were verified to exist by listing their directories and reading the primary entrypoint files (`metadata.rb` and the default recipe).

### MODULE INVENTORY

- **cache**
  - **Description**: Configures caching services – installs Memcached, configures Redis with authentication, creates Redis log directory, and patches Redis configuration via a Ruby block.
  - **Path**: `cookbooks/cache`
  - **Technology**: Chef
  - **Key Features**: Memcached installation, Redis with password, custom Ruby block for idempotent config cleanup.

- **fastapi-tutorial**
  - **Description**: Deploys a FastAPI tutorial application: installs Python 3, creates a virtual environment, clones the source repo, installs Python dependencies, creates a PostgreSQL database and user, writes an `.env` file, and installs a systemd service.
  - **Path**: `cookbooks/fastapi-tutorial`
  - **Technology**: Chef
  - **Key Features**: Python 3 + venv, PostgreSQL DB creation, systemd service, inline credentials.

- **nginx-multisite**
  - **Description**: Sets up Nginx with multiple SSL‑enabled sub‑domains, firewall (UFW), Fail2Ban, hardening sysctl tweaks, and site configuration via templates. Generates self‑signed certificates for development.
  - **Path**: `cookbooks/nginx-multisite`
  - **Technology**: Chef
  - **Key Features**: Nginx package, per‑site document roots, SSL cert generation, UFW rules, Fail2Ban, SSH hardening.

**CRITICAL PATH VERIFICATION**: Each module path was confirmed with `list_directory` and the entrypoint files (`metadata.rb`, `recipes/default.rb` or other primary recipes) were read to validate purpose.

---

### Infrastructure Files

- `Berksfile` – declares local cookbook paths and external dependencies (`nginx`, `memcached`, `redisio`).
- `solo.json` – defines the run list and node attributes (site definitions, SSL paths, security flags). This will be translated to Ansible inventory/group_vars.
- `solo.rb` – Chef Solo configuration (cookbook paths, log level). Not needed for Ansible but informs directory layout.
- `Vagrantfile` – defines a Fedora 42 VM, private network, port forwards, and libvirt provider settings. Will be used to create an analogous Vagrant/Ansible provisioning setup.
- `vagrant-provision.sh` – shell script that installs Chef, runs Berkshelf, and executes Chef Solo. The script outlines the bootstrap steps (system update, package install) that can be duplicated in an Ansible playbook.

---

## Target Details

- **Operating System**: The Vagrant box is `generic/fedora42`; the cookbooks advertise support for Ubuntu ≥ 18.04 and CentOS ≥ 7, but the test environment runs Fedora 42. The Ansible target will default to **Fedora 42** (or any RHEL‑compatible distro) and will include OS‑specific package manager abstractions (`dnf` vs `apt`).
- **Virtual Machine Technology**: Libvirt provider is used (`config.vm.provider "libvirt"`). No cloud‑specific tooling is present.
- **Cloud Platform**: Not specified – the stack is intended for on‑prem Vagrant testing.

---

## Migration Approach

### Key Dependencies to Address

| Dependency | Current Source | Ansible Equivalent |
|------------|----------------|--------------------|
| `nginx` cookbook | Supermarket, `~> 12.0` | `ansible.builtin.package` + `community.nginx` collection or `geerlingguy.nginx` role |
| `memcached` cookbook | Supermarket, `~> 6.0` | `ansible.builtin.package` for `memcached`; configuration via `template` |
| `redisio` cookbook | Supermarket, `~> 7.2.4` | `community.general.redis` role or custom playbook using `ansible.builtin.package` + `template` for `/etc/redis/redis.conf` |
| `fail2ban` (installed via package) | Chef `package` resource | `ansible.builtin.package` + `geerlingguy.fail2ban` role |
| `ufw` / firewall | `execute` resources | `ansible.posix.firewalld` on Fedora or `community.general.ufw` on Ubuntu |
| Systemd services (`fastapi-tutorial`, `nginx`) | `service` & `file` resources | `ansible.builtin.systemd` with unit files supplied via `template` |
| Self‑signed SSL generation | `openssl` command in `execute` block | `community.crypto.openssl_certificate` or `ansible.builtin.command` wrapped in a handler |

### Security Considerations

- **Hard‑coded credentials**: Redis password (`redis_secure_password_123`) and PostgreSQL user/password (`fastapi`/`fastapi_password`) are stored directly in Chef recipes. Migration must move these into Ansible Vault or an external secrets manager and reference them via `{{ vault_... }}`.
- **SSH hardening**: The `security.rb` recipe edits `/etc/ssh/sshd_config`. Ansible will template the SSH config and use the `lineinfile` module for idempotent changes.
- **UFW/Firewall**: Commands are executed conditionally. In Ansible, use the appropriate firewall module ensuring idempotent rule management.
- **Fail2ban configuration**: Templated jail file contains regexes; copy via `template` and restart service with a handler.
- **SSL certificates**: Self‑signed certs are generated on‑the‑fly. Consider generating them once during provisioning and storing them securely; replace with CA‑signed certificates in production.

### Technical Challenges

1. **Idempotency of Ruby‑block patches** – The `cache` cookbook uses a Ruby block to edit the Redis config file. In Ansible this will become a series of `replace`/`lineinfile` tasks with `creates` checks.
2. **Dynamic site definitions** – Nginx sites are defined in `solo.json`. Translating this to Ansible will involve a dictionary in `group_vars/all.yml` and a loop that renders the `site.conf.j2` template for each site.
3. **Cross‑platform package management** – Original cookbooks support Ubuntu and CentOS; the test VM is Fedora. Ansible playbooks must abstract package names using `ansible_os_family` conditionals.
4. **Vagrant‑Ansible integration** – The current provisioning script installs Chef on the guest. The new workflow will use `config.vm.provision "ansible"` in the Vagrantfile, requiring the host to have Ansible installed and the appropriate inventory.

### Migration Order

1. **Foundational Infrastructure** – Base playbook that installs system packages, configures firewall, and applies SSH hardening.
2. **Caching Layer (`cache` cookbook)** – Migrate Memcached and Redis, externalize passwords, replace Ruby‑block edits with Ansible tasks.
3. **Web Stack (`nginx-multisite` cookbook)** – Translate Nginx installation, templating, SSL generation, and site provisioning.
4. **Application Layer (`fastapi-tutorial` cookbook)** – Migrate Python environment, PostgreSQL DB/user creation, `.env` handling, and systemd service deployment.
5. **Testing & Validation** – Use the existing Vagrant environment to spin up the Ansible‑provisioned VM, run integration tests (curl each site, API call to FastAPI), and compare behavior with the original Chef run.

### Assumptions

- The repository will continue to be used in a Vagrant + libvirt test environment; no immediate cloud migration is planned.
- All external cookbook functionality can be replicated with Ansible core modules or well‑maintained community collections (e.g., `geerlingguy.nginx`, `community.general.redis`).
- Secrets that are currently in plain text will be migrated to Ansible Vault; the organization has Vault tooling available.
- No custom Ruby resources beyond the simple `lineinfile.rb` resource are used – the resource file is not required for Ansible conversion.
- Target hosts will run a recent Fedora/RedHat or Ubuntu release with systemd.

---

## Recommended Next Steps for the Team

1. **Kick‑off meeting** – Agree on the Ansible version, collection set, and Vault strategy.
2. **Create an Ansible project skeleton** – `inventories/`, `group_vars/`, `playbooks/`, `templates/`.
3. **Port the `cache` cookbook** – Validate Redis password handling and Memcached service.
4. **Port the `nginx-multisite` cookbook** – Build the site dictionary in `group_vars`, test templating.
5. **Port the `fastapi-tutorial` cookbook** – Ensure Python virtualenv and systemd service work on Fedora.
6. **Update Vagrantfile** – Replace the shell provisioner with the Ansible provisioner.
7. **Automated testing** – Add Molecule tests for each role/playbook.
8. **Documentation** – Record migration decisions, Vault secret locations, and any deviations from the original Chef behavior.

---

*Prepared by the Migration Planning Agent*