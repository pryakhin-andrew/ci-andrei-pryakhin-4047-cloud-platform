-- Run once on the primary as the postgres superuser by infra/vm/postgres.sh.
-- Passwords come from SSM Parameter Store through environment variables, never from this file
-- or the command line. passwordcheck (min length from the variant) checks every one of them.
\set ON_ERROR_STOP on
\getenv admin_pw ADMIN_PW
\getenv rw_pw APP_RW_PW
\getenv ro_pw APP_RO_PW
\getenv repl_pw REPLICATOR_PW

SET password_encryption = 'scram-sha-256';

CREATE ROLE admin      LOGIN PASSWORD :'admin_pw' CREATEROLE;
CREATE ROLE app_rw     LOGIN PASSWORD :'rw_pw'    CONNECTION LIMIT 50;
CREATE ROLE app_ro     LOGIN PASSWORD :'ro_pw'    CONNECTION LIMIT 10;
CREATE ROLE replicator LOGIN REPLICATION PASSWORD :'repl_pw';

CREATE DATABASE campus OWNER admin;

\connect campus

REVOKE ALL ON DATABASE campus FROM PUBLIC;
GRANT CONNECT ON DATABASE campus TO app_rw, app_ro;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
ALTER SCHEMA public OWNER TO admin;
GRANT USAGE ON SCHEMA public TO app_rw, app_ro;

SET ROLE admin;

CREATE TABLE items (
    id              SERIAL PRIMARY KEY,
    title           VARCHAR(200) NOT NULL,
    description     TEXT NOT NULL,
    created_at      TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    attachment_key  VARCHAR(300),
    attachment_name VARCHAR(200),
    attachment_type VARCHAR(100)
);

ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_rw;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO app_rw;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO app_ro;

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_rw;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_ro;

RESET ROLE;
