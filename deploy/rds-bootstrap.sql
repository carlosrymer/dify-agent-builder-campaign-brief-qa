-- Run once against the RDS instance as the master user, before installing the
-- chart. The in-cluster Postgres does this from an initdb script; RDS has no
-- equivalent hook, so it is a manual step.
CREATE DATABASE dify_plugin;
CREATE DATABASE dify_vector;
\connect dify_vector
CREATE EXTENSION IF NOT EXISTS vector;
