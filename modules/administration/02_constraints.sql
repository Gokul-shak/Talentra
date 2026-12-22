-- =============================================================================
-- Module 2: administration — 02_constraints.sql
-- =============================================================================

-- Email normalization trigger function (guarantees lowercase trimmed email)
CREATE OR REPLACE FUNCTION administration.fn_normalize_user_email()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.email := LOWER(BTRIM(NEW.email));
    RETURN NEW;
END;
$$;

-- Check constraints
SELECT public.fn_ensure_constraint('administration', 'user_account', 'ck_user_account_email_lower', 'CHECK (email = LOWER(email) AND email ~ ''^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$'')');
SELECT public.fn_ensure_constraint('administration', 'user_account', 'ck_user_account_phone_e164', 'CHECK (phone_e164 IS NULL OR phone_e164 ~ ''^\+[1-9][0-9]{6,14}$'')');
SELECT public.fn_ensure_constraint('administration', 'user_credential', 'ck_user_cred_failed_nonneg', 'CHECK (failed_attempt_count >= 0)');
SELECT public.fn_ensure_constraint('administration', 'user_credential', 'ck_user_cred_secret_or_idp', 'CHECK (password_hash IS NOT NULL OR (external_idp_provider IS NOT NULL AND external_idp_subject_ref IS NOT NULL))');
SELECT public.fn_ensure_constraint('administration', 'user_role', 'ck_user_role_expiry', 'CHECK (expires_at IS NULL OR expires_at > assigned_at)');
SELECT public.fn_ensure_constraint('administration', 'consent_record', 'ck_consent_withdrawn_after', 'CHECK (withdrawn_at IS NULL OR withdrawn_at >= granted_at)');
SELECT public.fn_ensure_constraint('administration', 'user_block', 'ck_user_block_target', 'CHECK (blocked_user_account_id IS NOT NULL OR blocked_organisation_id IS NOT NULL)');
SELECT public.fn_ensure_constraint('administration', 'user_block', 'ck_user_block_no_self', 'CHECK (blocked_user_account_id IS NULL OR blocked_user_account_id <> blocker_user_account_id)');
SELECT public.fn_ensure_constraint('administration', 'system_error_log', 'ck_sys_err_resolved_after', 'CHECK (resolved_at IS NULL OR resolved_at >= occurred_at)');

-- Unique constraints
SELECT public.fn_ensure_constraint('administration', 'role_permission', 'uq_role_permission_pair', 'UNIQUE (role_id, permission_id)');
SELECT public.fn_ensure_constraint('administration', 'user_role', 'uq_user_role_pair', 'UNIQUE (user_account_id, role_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('administration', 'user_account', 'fk_user_acc_primary_role', 'FOREIGN KEY (primary_role_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'user_account', 'fk_user_acc_pref_lang', 'FOREIGN KEY (preferred_language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('administration', 'user_account', 'fk_user_acc_status', 'FOREIGN KEY (account_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'user_account', 'fk_user_acc_created_by', 'FOREIGN KEY (created_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('administration', 'user_account', 'fk_user_acc_updated_by', 'FOREIGN KEY (updated_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('administration', 'user_credential', 'fk_user_cred_account', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('administration', 'user_credential', 'fk_user_cred_type', 'FOREIGN KEY (credential_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('administration', 'role_permission', 'fk_role_perm_role', 'FOREIGN KEY (role_id) REFERENCES administration.role(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('administration', 'role_permission', 'fk_role_perm_perm', 'FOREIGN KEY (permission_id) REFERENCES administration.permission(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('administration', 'user_role', 'fk_user_role_account', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('administration', 'user_role', 'fk_user_role_role', 'FOREIGN KEY (role_id) REFERENCES administration.role(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('administration', 'consent_record', 'fk_consent_account', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'consent_record', 'fk_consent_type', 'FOREIGN KEY (consent_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'consent_record', 'fk_consent_channel', 'FOREIGN KEY (source_channel_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- administration.audit_log is append-only, so SET NULL can never succeed: use RESTRICT and
-- soft-delete the parent. Replace the constraint on databases installed earlier.
DO $$
DECLARE
    v_name TEXT;
BEGIN
    FOR v_name IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'administration.audit_log'::REGCLASS AND confdeltype = 'n'
          AND conname IN ('fk_audit_log_actor')
    LOOP
        EXECUTE format('ALTER TABLE administration.audit_log DROP CONSTRAINT %I', v_name);
    END LOOP;
END;
$$;
SELECT public.fn_ensure_constraint('administration', 'audit_log', 'fk_audit_log_actor', 'FOREIGN KEY (actor_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'audit_log', 'fk_audit_log_action', 'FOREIGN KEY (action_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('administration', 'user_block', 'fk_user_block_blocker', 'FOREIGN KEY (blocker_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'user_block', 'fk_user_block_blocked_usr', 'FOREIGN KEY (blocked_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'user_block', 'fk_user_block_blocked_org', 'FOREIGN KEY (blocked_organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'user_block', 'fk_user_block_scope', 'FOREIGN KEY (block_scope_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('administration', 'system_error_log', 'fk_sys_err_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('administration', 'system_error_log', 'fk_sys_err_severity', 'FOREIGN KEY (severity_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('administration', 'system_error_log', 'fk_sys_err_resolved_by', 'FOREIGN KEY (resolved_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

-- Triggers
CREATE OR REPLACE TRIGGER trg_user_account_norm_email BEFORE INSERT OR UPDATE ON administration.user_account FOR EACH ROW EXECUTE FUNCTION administration.fn_normalize_user_email();
CREATE OR REPLACE TRIGGER trg_user_account_updated_at BEFORE UPDATE ON administration.user_account FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_credential_updated_at BEFORE UPDATE ON administration.user_credential FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_role_updated_at BEFORE UPDATE ON administration.role FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_permission_updated_at BEFORE UPDATE ON administration.permission FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_role_permission_updated_at BEFORE UPDATE ON administration.role_permission FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_role_updated_at BEFORE UPDATE ON administration.user_role FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_consent_record_updated_at BEFORE UPDATE ON administration.consent_record FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_block_updated_at BEFORE UPDATE ON administration.user_block FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_sys_err_log_updated_at BEFORE UPDATE ON administration.system_error_log FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- Strict append-only immutability on audit_log
CREATE OR REPLACE TRIGGER trg_audit_log_append_only
    BEFORE UPDATE OR DELETE ON administration.audit_log
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();
