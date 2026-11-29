\set ON_ERROR_STOP on
begin;
\i /tmp/dispatch_fallback_local_only.sql
rollback;
