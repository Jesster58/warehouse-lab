CREATE TEMP TABLE incoming (
    month_start date PRIMARY KEY, strength integer NOT NULL,
    disease integer NOT NULL, wounds integer NOT NULL, other integer NOT NULL
) ON COMMIT DROP;
COPY incoming FROM STDIN WITH (FORMAT csv, HEADER true);
