-- Talentra native PostgreSQL partitioning strategy
-- No pg_partman dependency is required.
-- This file creates partitioned companion tables for controlled migration.

-- Monthly range partitions for append-only audit data.
CREATE TABLE IF NOT EXISTS administration.audit_log_partitioned (
    LIKE administration.audit_log INCLUDING DEFAULTS INCLUDING IDENTITY INCLUDING GENERATED INCLUDING STORAGE INCLUDING COMMENTS
) PARTITION BY RANGE (occurred_at);
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'administration.audit_log_partitioned'::regclass
          AND contype = 'p'
    ) THEN
        ALTER TABLE administration.audit_log_partitioned ADD PRIMARY KEY (id, occurred_at);
    END IF;
END $$;

DO $$
DECLARE
    partition_start date;
    partition_end date;
BEGIN
    FOR partition_start IN
        SELECT generate_series(
            date_trunc('month', now())::date - interval '12 months',
            date_trunc('month', now())::date + interval '12 months',
            interval '1 month'
        )::date
    LOOP
        partition_end := partition_start + interval '1 month';
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS administration.audit_log_%s PARTITION OF administration.audit_log_partitioned
             FOR VALUES FROM (%L) TO (%L)',
            to_char(partition_start, 'YYYYMM'),
            partition_start,
            partition_end
        );
    END LOOP;
END $$;

-- Monthly range partitions for immutable wallet ledger entries.
CREATE TABLE IF NOT EXISTS subscriptions.wallet_ledger_partitioned (
    LIKE subscriptions.wallet_ledger INCLUDING DEFAULTS INCLUDING IDENTITY INCLUDING GENERATED INCLUDING STORAGE INCLUDING COMMENTS
) PARTITION BY RANGE (occurred_at);
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'subscriptions.wallet_ledger_partitioned'::regclass
          AND contype = 'p'
    ) THEN
        ALTER TABLE subscriptions.wallet_ledger_partitioned ADD PRIMARY KEY (id, occurred_at);
    END IF;
END $$;

DO $$
DECLARE
    partition_start date;
    partition_end date;
BEGIN
    FOR partition_start IN
        SELECT generate_series(
            date_trunc('month', now())::date - interval '12 months',
            date_trunc('month', now())::date + interval '12 months',
            interval '1 month'
        )::date
    LOOP
        partition_end := partition_start + interval '1 month';
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS subscriptions.wallet_ledger_%s PARTITION OF subscriptions.wallet_ledger_partitioned
             FOR VALUES FROM (%L) TO (%L)',
            to_char(partition_start, 'YYYYMM'),
            partition_start,
            partition_end
        );
    END LOOP;
END $$;

-- Hash partitions for candidate skills.
CREATE TABLE IF NOT EXISTS profile.candidate_skill_partitioned (
    LIKE profile.candidate_skill INCLUDING DEFAULTS INCLUDING IDENTITY INCLUDING GENERATED INCLUDING STORAGE INCLUDING COMMENTS
) PARTITION BY HASH (candidate_id);
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'profile.candidate_skill_partitioned'::regclass
          AND contype = 'p'
    ) THEN
        ALTER TABLE profile.candidate_skill_partitioned ADD PRIMARY KEY (id, candidate_id);
    END IF;
END $$;

DO $$
DECLARE
    remainder integer;
BEGIN
    FOR remainder IN 0..31 LOOP
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS profile.candidate_skill_p%s PARTITION OF profile.candidate_skill_partitioned
             FOR VALUES WITH (MODULUS 32, REMAINDER %s)',
            lpad(remainder::text, 2, '0'),
            remainder
        );
    END LOOP;
END $$;

-- Append-only protection for partitioned audit and wallet ledger tables.
CREATE OR REPLACE TRIGGER trg_audit_log_partitioned_append_only
    BEFORE UPDATE OR DELETE ON administration.audit_log_partitioned
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();

CREATE OR REPLACE TRIGGER trg_wallet_ledger_partitioned_append_only
    BEFORE UPDATE OR DELETE ON subscriptions.wallet_ledger_partitioned
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();

-- Hash partitions for application records.
CREATE TABLE IF NOT EXISTS jobs_applications.application_partitioned (
    LIKE jobs_applications.application INCLUDING DEFAULTS INCLUDING IDENTITY INCLUDING GENERATED INCLUDING STORAGE INCLUDING COMMENTS
) PARTITION BY HASH (job_posting_id);
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'jobs_applications.application_partitioned'::regclass
          AND contype = 'p'
    ) THEN
        ALTER TABLE jobs_applications.application_partitioned ADD PRIMARY KEY (id, job_posting_id);
    END IF;
END $$;

DO $$
DECLARE
    remainder integer;
BEGIN
    FOR remainder IN 0..31 LOOP
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS jobs_applications.application_p%s PARTITION OF jobs_applications.application_partitioned
             FOR VALUES WITH (MODULUS 32, REMAINDER %s)',
            lpad(remainder::text, 2, '0'),
            remainder
        );
    END LOOP;
END $$;

DO $$
DECLARE
    parent_table regclass;
    identity_state "char";
BEGIN
    FOREACH parent_table IN ARRAY ARRAY[
        'administration.audit_log_partitioned'::regclass,
        'subscriptions.wallet_ledger_partitioned'::regclass,
        'profile.candidate_skill_partitioned'::regclass,
        'jobs_applications.application_partitioned'::regclass
    ]
    LOOP
        SELECT a.attidentity
        INTO identity_state
        FROM pg_attribute a
        WHERE a.attrelid = parent_table
          AND a.attname = 'id'
          AND NOT a.attisdropped;

        IF identity_state = '' THEN
            EXECUTE format(
                'ALTER TABLE %s ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY',
                parent_table
            );
        END IF;
    END LOOP;
END $$;

-- Monthly range partitions for notification deliveries: expired months are dropped
-- instead of deleted row by row.
CREATE TABLE IF NOT EXISTS notifications.notification_delivery_partitioned (
    LIKE notifications.notification_delivery INCLUDING DEFAULTS INCLUDING IDENTITY INCLUDING GENERATED INCLUDING STORAGE INCLUDING COMMENTS,
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);
CREATE INDEX IF NOT EXISTS idx_notif_deliv_part_user_unread
    ON notifications.notification_delivery_partitioned (recipient_user_account_id, created_at DESC) WHERE read_at IS NULL;

DO $$
DECLARE
    v_month DATE;
BEGIN
    FOR v_month IN
        SELECT generate_series(date_trunc('month', now()) - interval '12 months',
                               date_trunc('month', now()) + interval '12 months', interval '1 month')::DATE
    LOOP
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS notifications.notification_delivery_%s PARTITION OF notifications.notification_delivery_partitioned
             FOR VALUES FROM (%L) TO (%L)', to_char(v_month, 'YYYYMM'), v_month, v_month + interval '1 month');
    END LOOP;
END $$;
