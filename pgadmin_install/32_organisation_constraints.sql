-- =============================================================================
-- Module 3: organisation — 02_constraints.sql
-- =============================================================================

SELECT public.fn_ensure_constraint('organisation', 'organisation', 'ck_org_no_self_parent', 'CHECK (parent_organisation_id IS NULL OR parent_organisation_id <> id)');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'ck_org_founded_year', 'CHECK (founded_year IS NULL OR (founded_year BETWEEN 1800 AND 2100))');
SELECT public.fn_ensure_constraint('organisation', 'organisation_registration', 'ck_org_reg_dates', 'CHECK (expiry_date IS NULL OR issued_date IS NULL OR expiry_date >= issued_date)');
SELECT public.fn_ensure_constraint('organisation', 'organisation_member', 'ck_org_member_unassigned', 'CHECK (unassigned_at IS NULL OR unassigned_at >= assigned_at)');

-- Composite unique key to enforce company-scoped recruiter assignment in jobs_applications
SELECT public.fn_ensure_constraint('organisation', 'organisation_member', 'uq_org_member_id_org', 'UNIQUE (id, organisation_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_parent_org', 'FOREIGN KEY (parent_organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_type_lkp', 'FOREIGN KEY (organisation_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_industry', 'FOREIGN KEY (industry_id) REFERENCES master_data.industry(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_size_lkp', 'FOREIGN KEY (company_size_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_verif_status_lkp', 'FOREIGN KEY (verification_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_acc_status_lkp', 'FOREIGN KEY (account_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation', 'fk_org_verified_by', 'FOREIGN KEY (verified_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('organisation', 'organisation_location', 'fk_org_loc_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_location', 'fk_org_loc_type_lkp', 'FOREIGN KEY (location_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_location', 'fk_org_loc_city', 'FOREIGN KEY (city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('organisation', 'organisation_registration', 'fk_org_reg_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_registration', 'fk_org_reg_type_lkp', 'FOREIGN KEY (identifier_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_registration', 'fk_org_reg_country', 'FOREIGN KEY (country_id) REFERENCES master_data.country(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_registration', 'fk_org_reg_verif_lkp', 'FOREIGN KEY (verification_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('organisation', 'organisation_member', 'fk_org_member_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_member', 'fk_org_member_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_member', 'fk_org_member_role_lkp', 'FOREIGN KEY (member_role_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('organisation', 'organisation_verification_review', 'fk_org_ver_rev_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_verification_review', 'fk_org_ver_rev_reviewer', 'FOREIGN KEY (reviewer_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_verification_review', 'fk_org_ver_rev_prev', 'FOREIGN KEY (previous_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('organisation', 'organisation_verification_review', 'fk_org_ver_rev_new', 'FOREIGN KEY (new_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_organisation_updated_at BEFORE UPDATE ON organisation.organisation FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_org_location_updated_at BEFORE UPDATE ON organisation.organisation_location FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_org_registration_updated_at BEFORE UPDATE ON organisation.organisation_registration FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_org_member_updated_at BEFORE UPDATE ON organisation.organisation_member FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_org_verif_rev_updated_at BEFORE UPDATE ON organisation.organisation_verification_review FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
