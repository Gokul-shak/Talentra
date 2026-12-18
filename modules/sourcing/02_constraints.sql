-- =============================================================================
-- Module 8: sourcing — 02_constraints.sql
-- =============================================================================

-- Business rule function: Consultants can ONLY work on jobs open to consultants
CREATE OR REPLACE FUNCTION sourcing.fn_enforce_consultant_open_job()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_is_open BOOLEAN;
BEGIN
    SELECT jp.is_open_to_consultants
    INTO v_is_open
    FROM jobs_applications.job_posting jp
    WHERE jp.id = NEW.job_posting_id
      AND jp.deleted_at IS NULL;

    IF v_is_open IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Consultants can only work on job postings marked is_open_to_consultants = TRUE (job_posting_id=%).',
            NEW.job_posting_id
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

-- Business rule function: Blocked parties cannot outreach or shortlist a blocking candidate
CREATE OR REPLACE FUNCTION sourcing.fn_enforce_block_on_sourcing()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_candidate_user_id BIGINT;
    v_actor_user_id     BIGINT;
    v_actor_org_id      BIGINT;
BEGIN
    SELECT c.user_account_id INTO v_candidate_user_id
    FROM profile.candidate c
    WHERE c.id = NEW.candidate_id;

    IF TG_TABLE_NAME = 'outreach_recipient' THEN
        SELECT ob.created_by_user_account_id, ob.organisation_id
        INTO v_actor_user_id, v_actor_org_id
        FROM sourcing.outreach_batch ob
        WHERE ob.id = NEW.outreach_batch_id;
    ELSE
        v_actor_user_id := NEW.submitted_by_user_account_id;
        SELECT sr.organisation_id INTO v_actor_org_id
        FROM sourcing.sourcing_request sr
        WHERE sr.id = NEW.sourcing_request_id;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM administration.user_block ub
        WHERE ub.blocker_user_account_id = v_candidate_user_id
          AND ub.is_active = TRUE
          AND ub.deleted_at IS NULL
          AND (ub.expires_at IS NULL OR ub.expires_at > NOW())
          AND (
              ub.blocked_user_account_id = v_actor_user_id
              OR (v_actor_org_id IS NOT NULL AND ub.blocked_organisation_id = v_actor_org_id)
          )
    ) THEN
        RAISE EXCEPTION 'Action denied: candidate has blocked the requesting user or organisation.'
            USING ERRCODE = 'insufficient_privilege';
    END IF;

    RETURN NEW;
END;
$$;

-- Check constraints
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'ck_sourcing_req_target_pos', 'CHECK (target_submission_count IS NULL OR target_submission_count > 0)');
SELECT public.fn_ensure_constraint('sourcing', 'consultant_openness', 'ck_cons_open_max_mandates', 'CHECK (max_active_mandates IS NULL OR max_active_mandates > 0)');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'ck_outreach_batch_rec_nonneg', 'CHECK (total_recipient_count >= 0)');

-- Unique constraints
SELECT public.fn_ensure_constraint('sourcing', 'consultant_openness', 'uq_cons_openness_user', 'UNIQUE (consultant_user_account_id)');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request_response', 'uq_sourcing_resp_req_cons', 'UNIQUE (sourcing_request_id, consultant_user_account_id)');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_recipient', 'uq_outreach_rec_batch_cand', 'UNIQUE (outreach_batch_id, candidate_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_job', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_requester', 'FOREIGN KEY (requested_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_consultant', 'FOREIGN KEY (consultant_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_cons_org', 'FOREIGN KEY (consultant_organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request', 'fk_sourcing_req_status_lkp', 'FOREIGN KEY (request_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('sourcing', 'consultant_openness', 'fk_cons_open_user', 'FOREIGN KEY (consultant_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('sourcing', 'consultant_openness', 'fk_cons_open_org', 'FOREIGN KEY (consultant_organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request_response', 'fk_sourcing_resp_req', 'FOREIGN KEY (sourcing_request_id) REFERENCES sourcing.sourcing_request(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request_response', 'fk_sourcing_resp_cons', 'FOREIGN KEY (consultant_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_request_response', 'fk_sourcing_resp_status', 'FOREIGN KEY (response_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_job', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_req', 'FOREIGN KEY (sourcing_request_id) REFERENCES sourcing.sourcing_request(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_creator', 'FOREIGN KEY (created_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_chan_lkp', 'FOREIGN KEY (channel_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_batch', 'fk_outreach_batch_stat_lkp', 'FOREIGN KEY (batch_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('sourcing', 'outreach_recipient', 'fk_outreach_rec_batch', 'FOREIGN KEY (outreach_batch_id) REFERENCES sourcing.outreach_batch(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_recipient', 'fk_outreach_rec_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_recipient', 'fk_outreach_rec_user', 'FOREIGN KEY (recipient_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'outreach_recipient', 'fk_outreach_rec_stat_lkp', 'FOREIGN KEY (delivery_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('sourcing', 'sourcing_shortlist', 'fk_sourcing_short_req', 'FOREIGN KEY (sourcing_request_id) REFERENCES sourcing.sourcing_request(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_shortlist', 'fk_sourcing_short_job', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_shortlist', 'fk_sourcing_short_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_shortlist', 'fk_sourcing_short_actor', 'FOREIGN KEY (submitted_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('sourcing', 'sourcing_shortlist', 'fk_sourcing_short_status', 'FOREIGN KEY (shortlist_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_sourcing_req_open_job BEFORE INSERT OR UPDATE OF job_posting_id ON sourcing.sourcing_request FOR EACH ROW EXECUTE FUNCTION sourcing.fn_enforce_consultant_open_job();
CREATE OR REPLACE TRIGGER trg_sourcing_short_open_job BEFORE INSERT OR UPDATE OF job_posting_id ON sourcing.sourcing_shortlist FOR EACH ROW EXECUTE FUNCTION sourcing.fn_enforce_consultant_open_job();
CREATE OR REPLACE TRIGGER trg_outreach_rec_block_guard BEFORE INSERT ON sourcing.outreach_recipient FOR EACH ROW EXECUTE FUNCTION sourcing.fn_enforce_block_on_sourcing();
CREATE OR REPLACE TRIGGER trg_sourcing_short_block_guard BEFORE INSERT ON sourcing.sourcing_shortlist FOR EACH ROW EXECUTE FUNCTION sourcing.fn_enforce_block_on_sourcing();

CREATE OR REPLACE TRIGGER trg_sourcing_req_updated_at BEFORE UPDATE ON sourcing.sourcing_request FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cons_openness_updated_at BEFORE UPDATE ON sourcing.consultant_openness FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_sourcing_resp_updated_at BEFORE UPDATE ON sourcing.sourcing_request_response FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_outreach_batch_updated_at BEFORE UPDATE ON sourcing.outreach_batch FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_outreach_rec_updated_at BEFORE UPDATE ON sourcing.outreach_recipient FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_sourcing_short_updated_at BEFORE UPDATE ON sourcing.sourcing_shortlist FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
