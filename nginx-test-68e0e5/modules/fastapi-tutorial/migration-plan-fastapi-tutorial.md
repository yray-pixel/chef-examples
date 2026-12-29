---
source-path: cookbooks/fastapi-tutorial
---

# Migration Plan: fastapi-tutorial

**TLDR**: This cookbook installs Python and PostgreSQL packages, synchronizes a FastAPI application into `/opt/fastapi-tutorial`, creates a Python virtual environment, and installs application requirements. It enables and starts PostgreSQL, attempts database and role setup, creates application configuration and a service-unit file, and enables and starts the `fastapi-tutorial` service. A database credential is hardcoded in the database setup command. The repository URL and revision, application connection details, and service configuration values are not verified by the available analysis.

## Service Type and Instances

**Service Type**: Application Server with a PostgreSQL dependency.

**Configured Instances**:
- **`fastapi-tutorial`**: FastAPI application managed by a service resource.
  - Location/Path: Application directory `/opt/fastapi-tutorial`; service-unit file `/etc/systemd/system/fastapi-tutorial.service`.
  - Port/Socket: Not verified by the available analysis.
  - Key Config: The recipe creates an application configuration file and a service-unit file. Their contents and runtime settings are not verified.

- **`postgresql`**: PostgreSQL service enabled and started by the recipe.
  - Location/Path: Package-managed; no data directory is configured by the cookbook.
  - Port/Socket: Not verified by the available analysis.
  - Key Config: The recipe attempts database and role setup as the `postgres` OS user. Creation command failures are suppressed with `|| true`.

- **`fastapi_db`**: Database the recipe attempts to create.
  - Location/Path: PostgreSQL package-managed location; no data directory is configured by the cookbook.
  - Port/Socket: Not verified by the available analysis.
  - Key Config: The recipe attempts to create role `fastapi`, create `fastapi_db` owned by that role, and grant privileges. Creation command failures are suppressed with `|| true`.

## File Structure

**Recipes:**
```text
cookbooks/fastapi-tutorial/recipes/default.rb
```

**Providers:**
```text
```

**Templates:**
```text
```

**Attributes:**
```text
No attribute files or cookbook attribute values were provided in the structured analysis.
```

**Files:**
```text
```

The recipe creates configuration files inline; there are no cookbook template or static-file deployments in the execution tree.

## Attributes

No analyzed cookbook attributes or effective cookbook values were provided. There are no default-level or override-level groups, effective values, source files, precedence levels, or reset notes to report.

## Module Explanation

The cookbook performs operations in this order. There are no included recipes or custom resources.

1. **Default recipe** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Installs `python3`, `python3-pip`, `python3-venv`, `git`, `postgresql`, `postgresql-contrib`, and `libpq-dev`. No package versions are pinned.
   - Creates `/opt/fastapi-tutorial`.
   - Synchronizes a Git repository into `/opt/fastapi-tutorial`. The repository URL and revision are not verified.
   - Runs `python3 -m venv /opt/fastapi-tutorial/venv`. Whether this resource has a `creates` guard is not verified.
   - Installs requirements using `/opt/fastapi-tutorial/venv/bin/pip install -r /opt/fastapi-tutorial/requirements.txt`.
   - Enables and starts the `postgresql` service.
   - Runs database setup as the `postgres` OS user. It attempts to create role `fastapi`, create database `fastapi_db` owned by `fastapi`, and grant privileges. Each SQL command is followed by `|| true`, suppressing command failures.
   - Creates `/opt/fastapi-tutorial/.env`. Its contents are not verified.
   - Creates `/etc/systemd/system/fastapi-tutorial.service`. Its contents are not verified.
   - Includes an execute resource for `systemctl daemon-reload`; notification behavior is not verified.
   - Enables and starts the `fastapi-tutorial` service.
   - Resources in execution-tree order: `package` (1 declaration, 7 packages), `directory` (1), `git` (1), `execute` (1, create virtual environment), `execute` (1, install dependencies), `service` (1, PostgreSQL), `execute` (1, database setup), `file` (1, `.env`), `file` (1, systemd unit), `execute` (1, systemd reload), `service` (1, FastAPI application).
   - Iterations: No collection iteration is present in the execution tree.

## Dependencies

**External cookbook dependencies**: None listed in the provided cookbook metadata.  
**System package dependencies**: `python3`, `python3-pip`, `python3-venv`, `git`, `postgresql`, `postgresql-contrib`, `libpq-dev`.  
**Service dependencies**: `postgresql` and `fastapi-tutorial`. The service-unit ordering details are not verified.

## Credentials

**Detection Summary**: One hardcoded database credential is detected in the database role creation command in one file. Its use in application configuration is not verified.

**Source**:
  - **Provider**: Hardcoded in cookbook source; no external secret provider detected.
  - **URL**: None detected.
  - **Path**: No data bag, Vault path, or secret-store path detected.

### PostgreSQL database credential
- **Variable(s)**: No named Chef attribute or variable; the credential is embedded as a literal in the recipe.
- **Inputs**:
  - Database setup: `sudo -u postgres psql -c "CREATE USER fastapi WITH PASSWORD '<redacted>';"`.
  - The role name and local PostgreSQL execution context are non-secret details. The command runs `psql` as the `postgres` OS user; no separate secret-store authentication is detected.
  - The contents of `/opt/fastapi-tutorial/.env`, including whether it consumes this credential, are not verified.
- **Source file(s)**: `cookbooks/fastapi-tutorial/recipes/default.rb` (database setup command).
- **Current storage**: Hardcoded in the recipe. Storage or use in application configuration is not verified.
- **Usage context**: PostgreSQL role creation. Application authentication usage is not verified.

For the Ansible migration, obtain the credential through the organization’s approved secret-management mechanism. Do not place the literal in playbooks, inventory, or logs.

## Checks for the Migration

**Files to verify**:
- `/opt/fastapi-tutorial/.env`
- `/etc/systemd/system/fastapi-tutorial.service`
- `/opt/fastapi-tutorial/requirements.txt`
- `/opt/fastapi-tutorial/venv`

**Service endpoints to check**:
- FastAPI: Port and bind address are not verified.
- PostgreSQL: Listen address and port are not verified.

**Templates rendered**: None. No Chef templates are rendered. The recipe creates two files from inline content: `/opt/fastapi-tutorial/.env` and `/etc/systemd/system/fastapi-tutorial.service`. Their contents are not verified.

## Pre-flight checks:

```bash
# PostgreSQL instance
systemctl status postgresql
sudo -u postgres psql -d fastapi_db -c "SELECT current_database();"
sudo -u postgres psql -d fastapi_db -c \
  "SELECT rolname FROM pg_roles WHERE rolname = 'fastapi';"

# FastAPI application instance
systemctl status fastapi-tutorial
systemctl show fastapi-tutorial --property=ActiveState,SubState,UnitFileState
test -f /opt/fastapi-tutorial/.env
test -f /etc/systemd/system/fastapi-tutorial.service
test -f /opt/fastapi-tutorial/requirements.txt
test -x /opt/fastapi-tutorial/venv/bin/python
test -x /opt/fastapi-tutorial/venv/bin/uvicorn
/opt/fastapi-tutorial/venv/bin/pip check

# Review application configuration and service-unit contents securely.
# Do not display or log secret values.
# Verify listening ports and connectivity against the migrated configuration.

# Logs
journalctl -u fastapi-tutorial -n 100 --no-pager
journalctl -u postgresql -n 100 --no-pager
```