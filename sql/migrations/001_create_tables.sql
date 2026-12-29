-- Şemaları ve ilk tabloları oluşturur. Gerekçeler: docs/DATABASE.md

BEGIN;

CREATE EXTENSION IF NOT EXISTS timescaledb;

CREATE SCHEMA metrics;

CREATE TABLE metrics.servers (
    server_id integer PRIMARY KEY,
    name      text    NOT NULL UNIQUE,
    cores     integer NOT NULL,
    os        text    NOT NULL
);

-- city ve country ayrı bir listeden eşleştiriliyor; yeni bir veri merkezi için henüz boş olabilir.
CREATE TABLE metrics.cdn_pops (
    cdn_pop_id integer PRIMARY KEY,
    code       text    NOT NULL UNIQUE,
    city       text,
    country    text
);

-- server_id yalnız sunucu, cdn_pop_id yalnız CDN serilerinde dolu.
CREATE TABLE metrics.series (
    series_id   integer PRIMARY KEY,
    entity_type text    NOT NULL,
    entity      text    NOT NULL,
    metric      text    NOT NULL,
    server_id   integer REFERENCES metrics.servers (server_id),
    cdn_pop_id  integer REFERENCES metrics.cdn_pops (cdn_pop_id),
    UNIQUE (entity_type, entity, metric)
);

CREATE TABLE metrics.measurements (
    series_id integer          NOT NULL REFERENCES metrics.series (series_id),
    ts        timestamptz      NOT NULL,
    value     double precision NOT NULL,
    PRIMARY KEY (series_id, ts)
);

SELECT create_hypertable('metrics.measurements', by_range('ts'));

CREATE SCHEMA ml;

-- Eğitilmeyen basit yöntemlerde (last_value) eğitim tarihleri boş.
CREATE TABLE ml.models (
    model_id      integer     PRIMARY KEY,
    name          text        NOT NULL,
    version       integer     NOT NULL,
    horizon       interval    NOT NULL,
    trained_at    timestamptz,
    train_start   timestamptz,
    train_end     timestamptz,
    mlflow_run_id text,
    UNIQUE (name, horizon, version)
);

CREATE TABLE ml.forecasts (
    model_id        integer          NOT NULL REFERENCES ml.models (model_id),
    series_id       integer          NOT NULL REFERENCES metrics.series (series_id),
    issued_at       timestamptz      NOT NULL,
    target_ts       timestamptz      NOT NULL,
    predicted_value double precision NOT NULL,
    PRIMARY KEY (model_id, series_id, issued_at, target_ts)
);

CREATE SCHEMA ops;

-- status: running, success, failed
CREATE TABLE ops.ingest_runs (
    run_id       integer     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job          text        NOT NULL,
    range_start  timestamptz NOT NULL,
    range_end    timestamptz NOT NULL,
    started_at   timestamptz NOT NULL,
    finished_at  timestamptz,
    rows_written integer,
    status       text        NOT NULL,
    error        text
);

CREATE SCHEMA reporting;

COMMIT;
