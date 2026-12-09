#!/bin/bash
# Evidence for the report: least-privilege roles and the passwordcheck policy. Run on the primary.
set -uo pipefail

run() {
  echo "== $1"
  runuser -u postgres -- psql -d campus -c "$2" 2>&1
  echo
}

run "roles" '\du'
run "table owner and grants" '\dp items'
run "app_ro cannot INSERT" "SET ROLE app_ro; INSERT INTO items (title, description, created_at) VALUES ('denied', '', now());"
run "app_ro can SELECT" "SET ROLE app_ro; SELECT count(*) FROM items;"
run "app_rw cannot DROP TABLE" "SET ROLE app_rw; DROP TABLE items;"
run "app_rw cannot CREATE TABLE" "SET ROLE app_rw; CREATE TABLE hack (id int);"
run "app_rw can INSERT" "SET ROLE app_rw; INSERT INTO items (title, description, created_at) VALUES ('Room A booked', 'roles drill', now()) RETURNING id;"
run "passwordcheck rejects 12 characters (minimum 13)" "CREATE ROLE weak_short LOGIN PASSWORD 'Rehearsal123';"
run "passwordcheck rejects letters only" "CREATE ROLE weak_letters LOGIN PASSWORD 'rehearsalrooms';"
run "passwordcheck accepts 13+ characters with letters and digits" "CREATE ROLE strong_demo LOGIN PASSWORD 'Rehearsal2026Room';"
run "cleanup" "DROP ROLE IF EXISTS strong_demo;"
