INSERT INTO dim_month SELECT month_start FROM incoming ON CONFLICT DO NOTHING;
INSERT INTO fact_strength AS f SELECT month_start,strength FROM incoming
ON CONFLICT (month_start) DO UPDATE SET strength=excluded.strength
WHERE f.strength IS DISTINCT FROM excluded.strength;

INSERT INTO fact_deaths AS f
SELECT i.month_start, h.cause_id, c.deaths
FROM incoming i
CROSS JOIN LATERAL (VALUES ('disease',i.disease),('wounds',i.wounds),('other',i.other)) c(code,deaths)
JOIN cause_history h ON h.code=c.code AND i.month_start >= h.valid_from
    AND (i.month_start < h.valid_until OR h.valid_until IS NULL)
ON CONFLICT (month_start,cause_id) DO UPDATE SET deaths=excluded.deaths
WHERE f.deaths IS DISTINCT FROM excluded.deaths;

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM incoming i LEFT JOIN monthly m USING (month_start)
        WHERE m.deaths IS DISTINCT FROM i.disease::bigint+i.wounds+i.other
    ) THEN RAISE EXCEPTION 'Source totals do not reconcile'; END IF;
END $$;
COMMIT;
