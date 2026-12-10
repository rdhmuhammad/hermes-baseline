-- =============================================================================
-- Hermes Agent - Idempotent Read-Only PostgreSQL Role Bootstrap Template
-- =============================================================================
-- Compatible with PostgreSQL 15+ (run via psql against your existing PostgreSQL server).
-- Reads DB_READONLY_USER, DB_READONLY_PASSWORD, and POSTGRES_DB from process
-- environment when set; falls back to explicit defaults below otherwise.
--
-- Usage against an external staging/production database:
--   DB_READONLY_USER=hermes_ro \
--   DB_READONLY_PASSWORD='<strong-password>' \
--   POSTGRES_DB='<target_db>' \
--   psql -v ON_ERROR_STOP=1 -h <host> -U <admin_user> -d <target_db> \
--        -f config/postgres/init-readonly-user.sql
--
-- Note: ALTER DEFAULT PRIVILEGES below applies to tables created by the role
-- executing this script. If a separate migration role owns tables in staging or
-- production, also run:
--   ALTER DEFAULT PRIVILEGES FOR ROLE <migration_role> IN SCHEMA public
--     GRANT SELECT ON TABLES TO hermes_ro;
-- =============================================================================

\set ro_user 'hermes_ro'
\set ro_pass 'CHANGE_ME_STRONG_DB_READONLY_PASSWORD'
\set target_db 'app_db'

\getenv ro_user DB_READONLY_USER
\getenv ro_pass DB_READONLY_PASSWORD
\getenv target_db POSTGRES_DB

SELECT set_config('hermes.ro_user', :'ro_user', false);
SELECT set_config('hermes.ro_pass', :'ro_pass', false);
SELECT set_config('hermes.target_db', :'target_db', false);

DO $$
DECLARE
    v_user text := current_setting('hermes.ro_user');
    v_pass text := current_setting('hermes.ro_pass');
    v_db   text := current_setting('hermes.target_db');
BEGIN
    IF v_user IS NULL OR btrim(v_user) = '' THEN
        RAISE EXCEPTION 'DB_READONLY_USER must not be empty';
    END IF;

    IF v_pass IS NULL OR btrim(v_pass) = '' THEN
        RAISE EXCEPTION 'DB_READONLY_PASSWORD must not be empty';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_user) THEN
        EXECUTE format(
            'CREATE ROLE %I LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION INHERIT',
            v_user,
            v_pass
        );
    ELSE
        EXECUTE format(
            'ALTER ROLE %I LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION INHERIT',
            v_user,
            v_pass
        );
    END IF;

    -- Enforce read-only transactions and bounded query execution at role level.
    EXECUTE format('ALTER ROLE %I SET default_transaction_read_only = on', v_user);
    EXECUTE format('ALTER ROLE %I SET statement_timeout = %L', v_user, '15s');
    EXECUTE format('ALTER ROLE %I SET lock_timeout = %L', v_user, '5s');

    -- Grant minimal read-only database and schema privileges.
    EXECUTE format('REVOKE CREATE ON SCHEMA public FROM %I', v_user);
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO %I', v_db, v_user);
    EXECUTE format('GRANT USAGE ON SCHEMA public TO %I', v_user);
    EXECUTE format('GRANT SELECT ON ALL TABLES IN SCHEMA public TO %I', v_user);
    EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO %I', v_user);

    -- Optional observability privilege: allows inspecting other sessions in
    -- pg_stat_activity for slow-query triage without granting write access or
    -- extra table reads. Revoke in strict-PII environments if SQL query text
    -- from other sessions must stay hidden.
    EXECUTE format('GRANT pg_read_all_stats TO %I', v_user);
END
$$;
