# MIGRATION FROM CHEF TO ANSIBLE

## Executive Summary

This repository is a Chef Solo configuration with three local cookbooks: `cache`, `fastapi-tutorial`, and `nginx-multisite`. Together they configure Memcached/Redis, a FastAPI application with PostgreSQL, and a multi-site Nginx host with TLS and security controls. Vagrant/libvirt provides a development VM, while Berkshelf resolves external Chef cookbook dependencies.

Migration complexity is **moderate**. The cookbook count is small, but the repository includes embedded credentials, imperative configuration changes, service ordering, and conflicting operating-system assumptions. Estimate **2–4 weeks** for one Ansible engineer, including design, conversion, testing, and documentation, provided platform, application, and security owners can review promptly. Production rollout, cloud integration, and application changes are outside this estimate.

## Module Migration Plan

This repository contains Chef cookbooks that need individual migration planning:

### MODULE INVENTORY

**CRITICAL PATH VERIFICATION:** Each listed cookbook directory is present in the supplied repository tree, and each has a `recipes/default.rb` entrypoint.

- **cache**:
  - Description: Configures Memcached and Redis, including a Redis log directory and a workaround that edits generated Redis configuration.
  - Path: `cookbooks/cache`
  - Technology: Chef
  - Key Features: Includes Memcached and Redis recipes; configures Redis on port 6379 with password authentication; enables Redis; modifies selected generated replication and client-buffer settings.
- **fastapi-tutorial**:
  - Description: Deploys the `dibanez/fastapi_tutorial` application, installs Python dependencies, and configures PostgreSQL plus a systemd service.
  - Path: `cookbooks/fastapi-tutorial`
  - Technology: Chef
  - Key Features: Python 3 and virtualenv; Git checkout of the mutable `main` branch; PostgreSQL database/user setup; application `.env`; Uvicorn service on port 8000.
- **nginx-multisite**:
  - Description: Configures Nginx for three sites—`test.cluster.local`, `ci.cluster.local`, and `status.cluster.local`—with self-signed TLS and baseline host security settings.
  - Path: `cookbooks/nginx-multisite`
  - Technology: Chef
  - Key Features: Nginx site configuration and static content; generated certificates; Fail2ban; UFW firewall rules; sysctl template; SSH hardening.

### Infrastructure Files

- `Berksfile`: Lists the three local cookbooks and Supermarket dependencies (`nginx`, `memcached`, and `redisio`) with version constraints. Replace Berkshelf with pinned Ansible collections/roles and a reproducible dependency-management process.
- `Vagrantfile`: Defines a `generic/fedora42` guest using the libvirt provider, VM resources, network/port forwarding, and a synced repository. Update the provisioning integration for Ansible and confirm the guest OS is compatible with the selected configuration.
- `vagrant-provision.sh`: Installs Chef and Berkshelf, vendors cookbook dependencies, and runs Chef Solo. Replace the Chef bootstrap and execution path with Ansible provisioning; review the use of remote `curl | bash` installation before any production-equivalent use.
- `solo.json`: Contains the Chef Solo run list and Nginx site, TLS path, Fail2ban/UFW, and SSH settings. Convert non-secret settings to Ansible inventory/group/host variables and move secrets into Ansible Vault or an approved secrets manager.
- `solo.rb`: Chef Solo cache and cookbook search paths. These settings are Chef-specific; document the corresponding Ansible project, inventory, and collection paths as needed.

### Target Details

- **Operating System**: Not settled. Vagrant selects Fedora 42, but `vagrant-provision.sh` uses `apt-get`; cookbook metadata supports Ubuntu 18.04+ and CentOS 7+, while the recipes include Debian/Ubuntu conventions such as `www-data`, UFW, and `sites-available`/`sites-enabled`. Resolve and test a single supported OS and version before conversion. If unclear, RHEL 9 may be used as a planning default, not as a verified target.
- **Virtual Machine Technology**: Vagrant with the libvirt provider (KVM/QEMU implied); VM box is `generic/fedora42`.
- **Cloud Platform**: Not specified; no cloud-specific configuration was identified.

## Migration Approach

### Key Dependencies to Address

- **Ansible Core**: Select and pin the supported version; define controller/Python requirements and a repeatable execution environment.
- **`nginx` cookbook (`~> 12.0`)**: Replace with Ansible-managed packages, templates, site configuration, service state, and handlers. Confirm whether the external cookbook adds behavior beyond the local recipe's direct Nginx resources.
- **`memcached` cookbook (`~> 6.0`)**: Replace with a maintained Ansible role/collection or explicit package, configuration, and service tasks.
- **`redisio` cookbook (`~> 7.2.4`)**: Replace with a maintained role/collection or explicit tasks. Reproduce the intended Redis configuration declaratively and remove the in-place Ruby rewrite after validating effective settings.
- **FastAPI runtime and database**: Preserve Python 3, pip/venv, Git, PostgreSQL, and application requirements. Pin the source revision and dependencies for repeatability; the current recipe tracks `main`.
- **OS-specific services and firewall**: Map package names, service names, filesystem paths, firewall implementation, and SSH controls to the chosen OS. Avoid assuming UFW behavior on Fedora/RHEL-family targets.

### Security Considerations

- **Embedded credentials**: `cookbooks/cache/recipes/default.rb` contains a literal Redis password; `cookbooks/fastapi-tutorial/recipes/default.rb` contains a PostgreSQL password in both SQL commands and the database URL. Treat these values as exposed and rotate them. Store replacements in Ansible Vault or an approved secret store, and avoid logging secret-bearing task output.
- **Application environment file**: The `.env` file is currently created with mode `0644` and includes the database credential. Use a dedicated service account, restrictive permissions, and secure variable handling.
- **Service identity and network exposure**: The FastAPI systemd unit runs as root and binds to `0.0.0.0:8000`. Use an unprivileged service identity and decide whether port 8000 should be reachable directly or only through a reverse proxy/firewall policy.
- **TLS certificates**: The Nginx recipe creates self-signed, 365-day RSA certificates for the configured sites. Treat these as development certificates; define production certificate issuance, renewal, trust, and private-key permissions. No private certificate files were listed in the repository tree.
- **Host security controls**: Preserve the configured default-deny UFW policy, SSH/HTTP/HTTPS allowances, Fail2ban, sysctl controls, and SSH restrictions. Test access before applying firewall or SSH changes to avoid locking out operators. Adapt service names and firewall mechanisms to the selected OS.
- **Idempotency and error handling**: The PostgreSQL shell commands use `|| true`, and Redis configuration is edited in place. Replace these with idempotent database modules and declarative configuration rather than suppressing errors or mutating generated files.

### Technical Challenges

- **Conflicting platform assumptions**: Fedora 42, `apt-get`, Ubuntu-oriented paths/users, and CentOS metadata do not form a consistent target. Decide the supported OS before designing roles; then validate packages, services, firewall, paths, and ownership.
- **Ordering and handlers**: The Nginx default recipe includes security, Nginx, SSL, and sites in a defined sequence. Model prerequisites and reloads explicitly in Ansible. Ensure certificates and templates exist before Nginx reload, and PostgreSQL is ready before application setup.
- **Application and database deployment**: Replace ad hoc SQL with idempotent database tasks, use a pinned Git revision, define virtualenv update behavior, and manage systemd reload/restart through handlers. Confirm rollback and application upgrade expectations with the application team.
- **Redis behavior**: Determine the required final configuration represented by the current workaround and external `redisio` cookbook. Validate against the chosen Redis version and role before removing the workaround.
- **Test environment parity**: Vagrant's configured private address and the provision script's printed address differ; optional hosts-file setup is commented out. Correct the test instructions and add smoke tests for site responses/TLS, firewall behavior, cache services, PostgreSQL, and the API.
- **Team coordination**: Assign platform ownership for OS and network choices, application ownership for FastAPI/database requirements, and security ownership for credentials, certificates, and host controls. Agree on inventory/variable conventions, code review, test gates, and operational documentation before parallel implementation.

### Migration Order

1. **Foundation and target decision**: Resolve OS/platform, define Ansible version and project structure, establish secret handling, and make Vagrant a repeatable Ansible test environment.
2. **cache**: Migrate Memcached and Redis. Validate external-role behavior and Redis configuration idempotency.
3. **fastapi-tutorial**: Migrate Python runtime, PostgreSQL, application checkout, environment configuration, and systemd service; coordinate credential rotation and service identity.
4. **nginx-multisite**: Migrate Nginx sites/content, TLS, Fail2ban, firewall, sysctl, and SSH policy. Validate all three sites and coordinate any API proxying/exposure.
5. **Integration and retirement**: Run end-to-end acceptance tests, compare desired state and service behavior, document rollback, then retire Chef/Berkshelf provisioning.

### Assumptions

- The three local directories with `recipes/default.rb` are the complete cookbook inventory shown in the supplied repository tree.
- Entrypoints and metadata are adequate for this high-level survey; detailed migration design should check supporting recipes, templates, attributes, and the external cookbook behavior.
- Vagrant/libvirt represents a development/test environment and does not necessarily represent production infrastructure.
- The production OS, cloud platform, certificate authority, and secret-management system are not specified. The OS assumptions conflict and require owner confirmation.
- The FastAPI repository and its `requirements.txt` are external; application compatibility and deployment requirements need application-team confirmation.
- The estimate assumes one Ansible engineer, timely stakeholder review, modest test development, and no substantial application redesign or cloud integration.