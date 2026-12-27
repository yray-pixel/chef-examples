---
source-path: cookbooks/fastapi-tutorial
---

# Migration Plan: fastapi-tutorial

**TLDR**: This cookbook provisions a FastAPI tutorial application on a single host. It installs system packages, creates a Python virtual environment, clones the source code, configures PostgreSQL, creates a database and user, writes an `.env` file with credentials, installs a systemd service for the FastAPI app, and starts both PostgreSQL and the FastAPI service.

## Service Type and Instances

**Service Type**: Application Server (FastAPI) with a PostgreSQL database dependency

**Configured Instances**:
- **fastapi-tutorial**: FastAPI application service
  - Location/Path: `/opt/fastapi-tutorial`
  - Virtualenv: `/opt/fastapi-tutorial/venv`
  - Systemd unit: `/etc/systemd/system/fastapi-tutorial.service`
  - Port: `8000` (exposed by the `uvicorn` command)
  - Database: PostgreSQL instance `fastapi_db` owned by user `fastapi`
  - Key Config:
    - `PROJECT_NAME="FastAPI Tutorial"`
    - `API_VERSION=1.0.0`
    - `DATABASE_URL=postgresql://fastapi:<REDACTED>@localhost/fastapi_db`

- **postgresql**: PostgreSQL server installed by the OS packages
  - Port: `5432`
  - Database: `fastapi_db`
  - User: `fastapi` (password `<REDACTED>`)

## File Structure

**MANDATORY: Preserve this section from the original plan.**
```
**Recipes:**
cookbooks/fastapi-tutorial/recipes/default.rb

**Providers:** *(none)*

**Templates:** *(none – file resources embed content directly)*

**Attributes:** *(none – the cookbook does not define attribute files)*

**Files:** *(none – no static files deployed via `cookbook_file` or `remote_file`)*
```

## Attributes

The cookbook does not define any attribute files (`attributes/*.rb`). All configuration values are hard‑coded in the recipe.

## Module Explanation

The cookbook performs operations in this order:

1. **package** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Installs required system packages: `python3`, `python3-pip`, `python3-venv`, `git`, `postgresql`, `postgresql-contrib`, `libpq-dev`.

2. **directory** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Creates application root directory `/opt/fastapi-tutorial`.
   - Owner/Group: `root` / `root`.
   - Mode: `0755`.

3. **git** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Clones repository `https://github.com/dibanez/fastapi_tutorial.git` (branch `main`) into `/opt/fastapi-tutorial`.

4. **execute[create_venv]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Creates Python virtual environment with command `python3 -m venv /opt/fastapi-tutorial/venv`.
   - Runs only if `/opt/fastapi-tutorial/venv` does not already exist.

5. **execute[install_dependencies]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Installs Python requirements: `/opt/fastapi-tutorial/venv/bin/pip install -r /opt/fastapi-tutorial/requirements.txt`.
   - Working directory: `/opt/fastapi-tutorial`.

6. **service[postgresql]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Enables and starts the PostgreSQL service (`[:enable, :start]`).

7. **execute[create_db_user]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Runs as user `postgres` to create the `fastapi` PostgreSQL user and `fastapi_db` database.
   - Commands (password redacted):
     ```sql
     CREATE USER fastapi WITH PASSWORD '<REDACTED>';
     CREATE DATABASE fastapi_db OWNER fastapi;
     GRANT ALL PRIVILEGES ON DATABASE fastapi_db TO fastapi;
     ```
   - Idempotent (uses `|| true` logic).

8. **file[/opt/fastapi-tutorial/.env]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Writes environment file with content (password redacted):
     ```
     PROJECT_NAME="FastAPI Tutorial"
     API_VERSION=1.0.0
     DATABASE_URL=postgresql://fastapi:<REDACTED>@localhost/fastapi_db
     ```
   - Mode: `0644`, Owner/Group: `root`.

9. **file[/etc/systemd/system/fastapi-tutorial.service]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - Deploys systemd unit with content:
     ```ini
     [Unit]
     Description=FastAPI Tutorial Service
     After=network.target postgresql.service

     [Service]
     Type=simple
     User=root
     WorkingDirectory=/opt/fastapi-tutorial
     Environment="PATH=/opt/fastapi-tutorial/venv/bin"
     ExecStart=/opt/fastapi-tutorial/venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
     Restart=always

     [Install]
     WantedBy=multi-user.target
     ```
   - Mode: `0644`, Owner/Group: `root`.
   - Notifies `execute[systemd_reload]` immediately after write.

10. **execute[systemd_reload]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
    - Reloads systemd daemon with command `systemctl daemon-reload`.
    - Action: `:nothing` (triggered by notification).

11. **service[fastapi-tutorial]** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
    - Enables and starts the FastAPI application service (`[:enable, :start]`).

## Dependencies

- **OS Packages**: `python3`, `python3-pip`, `python3-venv`, `git`, `postgresql`, `postgresql-contrib`, `libpq-dev`
- **External Services**: PostgreSQL (installed locally), network access for cloning the git repository
- **Systemd**: Required for managing both PostgreSQL and the FastAPI service

## Credentials

**Detection Summary**: 1 credential detected across 2 files (hard‑coded).

**Source**:
  - **Provider**: None detected
  - **URL**: N/A
  - **Path**: N/A

### PostgreSQL User Password
- **Variable(s)**: `fastapi_password` (inline string)
- **Inputs**: Used in `execute[create_db_user]` to create the PostgreSQL user and embedded in the `.env` file for `DATABASE_URL`.
- **Source file(s)**: `cookbooks/fastapi-tutorial/recipes/default.rb`
- **Current storage**: Hardcoded in recipe (plain text)
- **Usage context**: Required for PostgreSQL authentication of user `fastapi` and for FastAPI application to connect to the database.

*No encrypted data bags, Chef Vault items, Conjur variables, or external secret managers are used.*

## Checks for the Migration

**Files to verify**:
- `/opt/fastapi-tutorial/.env`
- `/etc/systemd/system/fastapi-tutorial.service`
- `/opt/fastapi-tutorial/venv/` (virtualenv presence)
- `/opt/fastapi-tutorial/requirements.txt` (installed dependencies)

**Service endpoints to check**:
- **PostgreSQL** – port `5432` (local)
- **FastAPI** – port `8000` (listening on all interfaces)

**Templates rendered**: None (file resources embed static content).

## Pre‑flight checks:
```bash
# 1. Verify required system packages are installed
dpkg -l | grep -E 'python3|python3-pip|python3-venv|git|postgresql|libpq-dev'

# 2. Verify PostgreSQL service status
systemctl status postgresql
ps aux | grep postgres

# 3. Verify PostgreSQL user and database for fastapi instance
sudo -u postgres psql -c "\du" | grep fastapi
sudo -u postgres psql -c "\l" | grep fastapi_db

# 4. Test database connectivity using the .env credentials (password redacted)
psql postgresql://fastapi:<REDACTED>@localhost/fastapi_db -c "SELECT version();"

# 5. Verify FastAPI virtual environment exists
test -d /opt/fastapi-tutorial/venv && echo "venv exists"

# 6. Verify required Python packages are installed inside the venv
/opt/fastapi-tutorial/venv/bin/pip freeze | grep uvicorn

# 7. Verify the systemd unit file is present and contains expected directives
grep -E 'ExecStart|WorkingDirectory' /etc/systemd/system/fastapi-tutorial.service

# 8. Reload systemd and ensure the FastAPI unit is recognized
systemctl daemon-reload
systemctl status fastapi-tutorial

# 9. Verify FastAPI service is listening on port 8000
ss -tlnp | grep ':8000' | grep fastapi-tutorial

# 10. Perform an HTTP health check
curl -I http://localhost:8000/health || echo "Health endpoint not reachable"

# 11. Verify .env file contents (redact password if needed)
grep -E 'PROJECT_NAME|API_VERSION|DATABASE_URL' /opt/fastapi-tutorial/.env
```