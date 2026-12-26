CREATE TABLE IF NOT EXISTS dim_month (
    month_start date PRIMARY KEY CHECK (extract(day FROM month_start) = 1),
    year_no int GENERATED ALWAYS AS (extract(year FROM month_start)::int) STORED
);

-- Effective dates are inclusive. A version ends just before the next one starts.
CREATE TABLE IF NOT EXISTS dim_cause (
    cause_id int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL CHECK (code IN ('disease','wounds','other')),
    label text NOT NULL CHECK (btrim(label) <> ''),
    valid_from date NOT NULL CHECK (extract(day FROM valid_from) = 1),
    UNIQUE (code, valid_from)
);
INSERT INTO dim_cause(code,label,valid_from)
SELECT code,label,date '0001-01-01'
FROM (VALUES ('disease','Disease'),('wounds','Wounds'),('other','Other')) v(code,label)
WHERE NOT EXISTS (SELECT FROM dim_cause d WHERE d.code=v.code);

CREATE OR REPLACE VIEW cause_history AS
SELECT *, lead(valid_from) OVER (PARTITION BY code ORDER BY valid_from) AS valid_until
FROM dim_cause;

-- Strength belongs to a month. Repeating it once per cause would triple the denominator.
CREATE TABLE IF NOT EXISTS fact_strength (
    month_start date PRIMARY KEY REFERENCES dim_month,
    strength integer NOT NULL CHECK (strength > 0)
);
CREATE TABLE IF NOT EXISTS fact_deaths (
    month_start date REFERENCES dim_month,
    cause_id integer REFERENCES dim_cause,
    deaths integer NOT NULL CHECK (deaths >= 0),
    PRIMARY KEY (month_start, cause_id)
);

-- Split an existing period, including retroactive changes. Keep later versions intact.
CREATE OR REPLACE FUNCTION change_label(p_code text, p_label text, effective date)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE old_id int; new_id int; previous text; starts date;
BEGIN
    PERFORM pg_advisory_xact_lock(185404);
    SELECT cause_id,label,valid_from INTO STRICT old_id,previous,starts
    FROM cause_history WHERE code=p_code AND effective >= valid_from
        AND (effective < valid_until OR valid_until IS NULL);
    IF previous = p_label THEN RETURN; END IF;
    IF starts = effective THEN RAISE EXCEPTION 'Conflicting version for % on %',p_code,effective; END IF;
    INSERT INTO dim_cause(code,label,valid_from) VALUES (p_code,p_label,effective)
    RETURNING cause_id INTO new_id;
    UPDATE fact_deaths SET cause_id=new_id WHERE cause_id=old_id AND month_start>=effective;
END $$;

CREATE OR REPLACE VIEW monthly AS
SELECT month_start, strength, deaths,
       round(1000.0 * deaths / strength, 2) AS deaths_per_1000
FROM fact_strength JOIN (
    SELECT month_start, sum(deaths) AS deaths FROM fact_deaths GROUP BY month_start
) d USING (month_start);
