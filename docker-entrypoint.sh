#!/bin/sh
# Render gives Postgres as DATABASE_URL (postgresql://user:pass@host[:port]/db).
# Spring needs a JDBC URL without the credentials, which come separately as
# DB_USERNAME and DB_PASSWORD. An explicit DB_URL always wins.
set -eu
if [ -z "${DB_URL:-}" ] && [ -n "${DATABASE_URL:-}" ]; then
  without_scheme="${DATABASE_URL#*://}"
  host_and_db="${without_scheme#*@}"
  export DB_URL="jdbc:postgresql://${host_and_db}"
fi
exec java -jar /app/app.jar "$@"
