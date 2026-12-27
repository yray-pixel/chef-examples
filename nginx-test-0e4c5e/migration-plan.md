# MIGRATION FROM CHEF TO ANSIBLE

## Executive Summary

This repository is a small Chef Solo/Vagrant configuration with three local cookbooks: `nginx-multisite`, `cache`, and `fastapi-tutorial`. It provisions an Nginx multi-site host with security controls and development TLS, Memcached/Redis, and a FastAPI/PostgreSQL application. The codebase is modest in size, but several imperative shell commands, stateful database setup, hardcoded credentials, and an apparent mismatch between the Fedora Vagrant image and Debian/Ubuntu provisioning commands increase migration and validation effort.

A reasonable estimate is **2–4 weeks** for a focused migration by one infrastructure engineer, including Ansible role/playbook development, secret and target-OS decisions, and integration testing. Add time if production requirements, supported distributions, certificate handling, or application deployment practices differ from this development-oriented configuration. Migrate using separate roles for each cookbook’s responsibility, with shared inventory/group variables and explicit validation in a disposable VM.

## Module Migration Plan

This repository contains Chef cookbooks that need individual migration planning:

### MODULE INVENTORY

**CRITICAL PATH VERIFICATION:** All cookbook paths below appear in the provided repository tree, and each cookbook’s `recipes/default.rb` and `metadata.rb` were reviewed.

- **nginx-multisite**:
    - Description: Configures Nginx virtual hosts for three configured local subdomains, installs test content, applies host security settings, and generates development self-signed TLS certificates.
    - Path: `cookbooks/nginx-multisite`
    - Technology: Chef
    - Key Features: Nginx service and configuration templates; per-site document roots and enabled-site links; fail2ban; UFW rules; sysctl hardening; SSH root/password-login controls; self-signed RSA certificates.
- **cache**:
    - Description: Installs Memcached and configures a Redis server using the Redis cookbook, including Redis service enablement and a post-generation configuration workaround.
    - Path: `cookbooks/cache`
    - Technology: Chef
    - Key Features: Memcached cookbook inclusion; Redis on port 6379; Redis log directory; configuration mutation to remove selected replication directives.
- **fastapi-tutorial**:
    - Description: Clones and runs a FastAPI tutorial application with a Python virtual environment, PostgreSQL service, application database/user, environment file, and systemd unit.
    - Path: `cookbooks/fastapi-tutorial`
    - Technology: Chef
    - Key Features: Git checkout of the `main` branch; pip requirements installation; PostgreSQL database setup; Uvicorn bound to all interfaces on port 8000; systemd service.

### Infrastructure Files

- `Berksfile`: Declares local cookbooks and Supermarket dependencies (`nginx`, `memcached`, `redisio`). Use Ansible collections/roles or native modules instead; pin and document any remaining external role/collection dependencies.
- `solo.json`: Chef Solo run list and site/security attributes. Translate these values into Ansible inventory/group variables, separating environment-specific settings from role defaults.
- `solo.rb`: Chef Solo cache and cookbook search paths. No direct Ansible equivalent is generally needed; establish Ansible configuration, inventory, and role paths.
- `Vagrantfile`: Defines a Vagrant VM using `generic/fedora42`, libvirt, private networking, port forwarding, and an rsync shared folder. Retain or replace as the Ansible test harness after resolving OS/provider assumptions.
- `vagrant-provision.sh`: Installs Chef and Berkshelf, vendors dependencies, then invokes Chef Solo. Replace with Ansible installation/invocation or use an Ansible Vagrant provisioner; do not retain the Chef bootstrap path.
- `cookbooks/nginx-multisite/attributes/default.rb`: Nginx site and security attributes are consumed by the recipes and configured through `solo.json`; inspect and translate their defaults alongside the site configuration during implementation.
- Cookbook templates and static files under `cookbooks/nginx-multisite/templates/` and `files/`: Nginx, site, fail2ban, and sysctl templates plus sample HTML content. Port template variables to Jinja2 and preserve the intended content/configuration. Review `resources/lineinfile.rb` for any resource compatibility before deciding whether it needs a native Ansible equivalent.

### Target Details

- **Operating System**: The cookbooks declare support for Ubuntu 18.04+ and CentOS 7+, but this does not establish their current tested target. The Vagrant image is Fedora 42. The provisioning script runs `apt-get`, which is incompatible with that Fedora image; resolve this mismatch before using it as the migration acceptance environment. Confirm package/service names and firewall behavior for the chosen supported OS. Do not assume Fedora is fully supported just because it is the Vagrant box.
- **Virtual Machine Technology**: Vagrant with the libvirt provider; the configuration requests 2 CPUs and 2 GiB RAM.
- **Cloud Platform**: Not specified. No cloud-specific configuration is evident in the reviewed files.

## Migration Approach

Create an Ansible control structure with inventory for the selected OS/environment and roles corresponding to the three cookbooks. Prefer native modules for packages, services, files, templates, users, PostgreSQL, and systemd; use handlers for service reloads/restarts. Keep application deployment, cache services, and web/security configuration independently testable. Add idempotence and convergence checks, then validate the combined host and externally reachable endpoints. Coordinate application, database, and security changes with the owners of the expected runtime and access policy.

### Key Dependencies to Address

- **Chef Infra/Chef Solo and Berkshelf**: Remove Chef installation, Berkshelf dependency resolution, and `chef-solo` execution. Use `ansible-core`, inventory, roles, and playbooks.
- **`nginx` cookbook `~> 12.0`**: Declared in `Berksfile`, but the reviewed local Nginx recipes install the OS package directly and do not include the external cookbook. Confirm whether it is actually required; if not, remove it from the dependency model. Otherwise replace its specific behavior with explicit Ansible tasks/handlers.
- **`memcached` cookbook `~> 6.0`**: Used by `cache` via `include_recipe`. Replace with Ansible package/service configuration; identify and test the desired Memcached configuration, which is not described in the reviewed default recipe.
- **`redisio` cookbook `~> 7.2.4`**: Used to install/configure Redis and enable its service. Replace with a maintained Ansible collection/role only if justified, or manage packages, configuration, and service directly. The current custom `ruby_block` edits generated configuration and should be replaced with a supported, deterministic configuration template/settings approach.
- **FastAPI source and Python requirements**: The cookbook clones `https://github.com/dibanez/fastapi_tutorial.git` at mutable branch `main` and installs requirements from the repository. Pin a release/commit and dependency versions, and confirm the repository’s continuing availability and deployment expectations.
- **PostgreSQL**: Provisioning installs distribution packages and executes SQL directly. Use Ansible PostgreSQL modules where appropriate (including the required Python driver) or controlled SQL tasks, with idempotent database/user creation and explicit authentication policy.
- **OpenSSL, fail2ban, UFW, sysctl, SSH**: Translate package/configuration/service tasks to native Ansible modules where available. Confirm the selected OS’s firewall tooling: UFW is Ubuntu/Debian-oriented and may not be appropriate for Fedora/CentOS.

### Security Considerations

- **Hardcoded Redis password**: `cookbooks/cache/recipes/default.rb` sets `redis_secure_password_123` directly in a cookbook attribute. Treat it as exposed, rotate it, and inject the replacement through Ansible Vault or an approved secret manager. Ensure it is not emitted in logs or rendered into world-readable files.
- **Hardcoded PostgreSQL credentials**: `fastapi-tutorial` embeds `fastapi_password` in SQL commands and the `.env` database URL. Treat it as exposed and rotate it. Store credentials encrypted; render the application environment file with restrictive ownership/mode and avoid command-line/log exposure.
- **Application service privilege and network exposure**: The systemd unit runs the FastAPI app as `root` and binds Uvicorn to `0.0.0.0:8000`. Assess whether the service should run as a dedicated least-privilege user and whether port 8000 should be reachable directly or only behind Nginx. The generated `.env` is mode `0644` and contains the database credential; tighten access.
- **TLS private keys**: Development certificates are self-signed, generated locally for 365 days, and private keys are placed under `/etc/ssl/private` with restrictive group/mode settings. Keep self-signed certificates limited to development; establish production certificate issuance/renewal and secure key distribution. Ensure Ansible tasks preserve restrictive key permissions and do not leak private material.
- **SSH, firewall, and host hardening**: `solo.json` requests root SSH login disabled and password authentication disabled; the security recipe configures fail2ban, UFW defaults and service ports, and sysctl settings. Validate these controls against the selected OS and access model before applying, particularly to avoid locking out administrators. Confirm the allowed ingress policy includes any required application/database access without exposing services unnecessarily.
- **Secrets management**: No Chef Vault/encrypted data bag usage or external secret provider was identified in reviewed files. The Redis and PostgreSQL credentials are literal values; certificates are generated on hosts rather than retrieved from a managed certificate service. Inventory any environment-specific secrets not represented in this sample before migration.

### Technical Challenges

- **OS and provisioner mismatch**: Vagrant selects Fedora 42 while the bootstrap script uses `apt-get`; recipe metadata lists Ubuntu/CentOS support and security uses UFW. Select a canonical target (and matching Vagrant image), then test package names, service names, firewall implementation, and PostgreSQL/Nginx paths there.
- **Idempotence of imperative operations**: `execute`/shell and SQL commands use limited guards or `|| true`; repeated runs may mask failures or produce drift. Replace with state-aware Ansible modules and verify database/user existence, service state, and configuration changes.
- **Cross-role ordering and service integration**: The app depends on PostgreSQL and Python packages; Nginx sites depend on attributes and certificate paths; cache cookbook dependencies install separate services. Define dependencies/handlers explicitly and confirm whether the app should be proxied by Nginx (the current recipes do not show such an upstream configuration).
- **Mutable application inputs**: Pulling the `main` branch and installing unpinned requirements can make builds non-reproducible. Pin the code revision and dependency set; decide how application upgrades and rollback will work.
- **Redis workaround and external cookbook behavior**: The cookbook edits generated Redis configuration after including `redisio`. Determine why these directives are removed and whether the behavior is still required for the target Redis version before replacing it with a maintained configuration.
- **Security behavior and potential lockout**: Firewall enablement and SSH changes are consequential. Stage them with explicit allowlists, recovery access, and non-production testing. The configured sites use local development hostnames and self-signed certificates, so production DNS/certificate expectations remain unknown.
- **Testing and coordination**: Assign owners for OS/platform decisions, application/database credentials, network policy, TLS, and service exposure. Use a representative disposable VM, test each role independently and together, and document operational ownership and rollback.

### Migration Order

1. **Foundation and target decisions**: Resolve Fedora-versus-Ubuntu/CentOS inconsistency, choose the production target, establish inventory, privilege/escalation, secret handling, and a repeatable Vagrant/test workflow.
2. **`cache`**: Migrate Memcached/Redis package, configuration, authentication, and service state. Rotate the exposed Redis credential and establish idempotent configuration before dependent application integration testing.
3. **`fastapi-tutorial`**: Pin the source revision/dependencies, create the database and application identity securely, deploy a least-privilege service, and validate health and port exposure. This has the greatest application/database and secret-management risk.
4. **`nginx-multisite`**: Migrate Nginx templates/sites and content, then TLS and host-hardening controls. Validate certificates, virtual hosts, firewall access, SSH recovery, and interactions with the FastAPI service.
5. **Integration and cutover**: Run a clean full convergence, verify repeated runs are stable, perform security and endpoint checks, document rollback, then retire Chef/Berkshelf provisioning.

### Assumptions

- The three directories containing `metadata.rb` and recipes are the complete local cookbook inventory shown in the supplied tree.
- The supplied repository tree is complete for this task; no additional policy, lock, CI, or environment files were provided.
- `solo.json` represents the intended example run list and configured sites/security settings, but may not represent production-specific values.
- The Vagrant configuration is a development/testing environment; the declared cookbook support and actual production OS have not been established.
- The `nginx` Berkshelf dependency may be unused by the local recipes; its necessity must be confirmed rather than assumed.
- The FastAPI source repository and its `main` branch are expected to remain accessible, but neither source stability nor requirements locking was verified.
- PostgreSQL provisioning appears intended for a single local development host. Database backup, migration, replication, and production data-retention requirements are unspecified.
- Self-signed certificates are intended for development, based on the recipe comment and provisioning output; production certificate issuance and renewal requirements are unknown.
- The repository does not show cloud-provider integration, production inventory, a CI pipeline, or a secrets-management integration.
- The timeline is an estimate for one engineer and assumes timely decisions from application/security/platform stakeholders; production hardening, data migration, or broad OS support could extend it.
