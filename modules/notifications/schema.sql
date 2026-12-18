-- Notifications, Preferences and Community Module Schema
-- Covers: Notification preferences, job alert preferences, language preference,
-- privacy settings, notification deliveries, community posts and reactions,
-- support tickets, FAQs, referral events
-- Engine: PostgreSQL

-- ============================================================================
-- NOTIFICATION_TEMPLATE
-- ============================================================================
CREATE TABLE notification_template (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(100) NOT NULL UNIQUE,               -- 'job_application_received', 'interview_scheduled', etc.
    name TEXT NOT NULL,
    description TEXT,
    channel VARCHAR(30) NOT NULL,                    -- 'email', 'sms', 'push', 'in_app', 'webhook'
    subject_template TEXT,                           -- For email/push
    body_template TEXT NOT NULL,                     -- Template with placeholders
    body_html_template TEXT,                         -- HTML version for email
    variables JSONB,                                 -- Schema of available variables
    default_language_id BIGINT REFERENCES master_data.language(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_system BOOLEAN NOT NULL DEFAULT FALSE,        -- System templates cannot be deleted
    version INTEGER NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_notification_template_code ON notification_template(code);
CREATE INDEX idx_notification_template_channel ON notification_template(channel);

-- ============================================================================
-- NOTIFICATION_TEMPLATE_TRANSLATION
-- ============================================================================
CREATE TABLE notification_template_translation (
    id BIGSERIAL PRIMARY KEY,
    template_id BIGINT NOT NULL REFERENCES notification_template(id) ON DELETE CASCADE,
    language_id BIGINT NOT NULL REFERENCES master_data.language(id) ON DELETE CASCADE,
    subject_template TEXT,
    body_template TEXT NOT NULL,
    body_html_template TEXT,
    is_approved BOOLEAN NOT NULL DEFAULT FALSE,
    approved_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_notif_template_trans_template_lang UNIQUE (template_id, language_id)
);

CREATE INDEX idx_notif_template_trans_template_id ON notification_template_translation(template_id);
CREATE INDEX idx_notif_template_trans_language_id ON notification_template_translation(language_id);

-- ============================================================================
-- NOTIFICATION_PREFERENCE (User-level preferences)
-- ============================================================================
CREATE TABLE notification_preference (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    template_id BIGINT NOT NULL REFERENCES notification_template(id) ON DELETE CASCADE,
    channel VARCHAR(30) NOT NULL,                    -- 'email', 'sms', 'push', 'in_app'
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    frequency VARCHAR(20) DEFAULT 'immediate',       -- 'immediate', 'hourly_digest', 'daily_digest', 'weekly_digest'
    quiet_hours_start TIME,                          -- User's local time
    quiet_hours_end TIME,
    timezone VARCHAR(50) DEFAULT 'UTC',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_notif_pref_user_template_channel UNIQUE (user_id, template_id, channel)
);

CREATE INDEX idx_notif_pref_user_id ON notification_preference(user_id);
CREATE INDEX idx_notif_pref_template_id ON notification_preference(template_id);

-- ============================================================================
-- JOB_ALERT_PREFERENCE
-- ============================================================================
CREATE TABLE job_alert_preference (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    frequency VARCHAR(20) NOT NULL DEFAULT 'daily',  -- 'instant', 'daily', 'weekly'
    filters_json JSONB NOT NULL,                     -- Search criteria
    channels JSONB NOT NULL DEFAULT '["email", "in_app"]', -- ['email', 'sms', 'push', 'in_app']
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    last_sent_at TIMESTAMPTZ,
    last_results_count INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_alert_pref_candidate_id ON job_alert_preference(candidate_profile_id);
CREATE INDEX idx_job_alert_pref_is_active ON job_alert_preference(is_active);

-- ============================================================================
-- LANGUAGE_PREFERENCE
-- ============================================================================
CREATE TABLE language_preference (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    language_id BIGINT NOT NULL REFERENCES master_data.language(id) ON DELETE CASCADE,
    preference_type VARCHAR(30) NOT NULL,            -- 'ui', 'content', 'communication'
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    proficiency VARCHAR(20),                         -- 'native', 'fluent', 'intermediate', 'basic'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_lang_pref_user_type_lang UNIQUE (user_id, preference_type, language_id)
);

CREATE INDEX idx_lang_pref_user_id ON language_preference(user_id);

-- ============================================================================
-- PRIVACY_SETTING
-- ============================================================================
CREATE TABLE privacy_setting (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    setting_key VARCHAR(100) NOT NULL,               -- 'profile_visibility', 'contact_visibility', 'activity_visibility', 'data_sharing', 'marketing_consent', 'analytics_consent'
    setting_value JSONB NOT NULL,                    -- Flexible structure per setting
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_privacy_setting_user_key UNIQUE (user_id, setting_key)
);

CREATE INDEX idx_privacy_setting_user_id ON privacy_setting(user_id);

-- ============================================================================
-- NOTIFICATION (The notification event)
-- ============================================================================
CREATE TABLE notification (
    id BIGSERIAL PRIMARY KEY,
    template_id BIGINT NOT NULL REFERENCES notification_template(id) ON DELETE RESTRICT,
    recipient_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    actor_user_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,  -- Who triggered
    organisation_id BIGINT REFERENCES organisation.organisation(id) ON DELETE SET NULL,
    priority VARCHAR(20) NOT NULL DEFAULT 'normal',  -- 'low', 'normal', 'high', 'urgent'
    category VARCHAR(50),                            -- 'job', 'application', 'message', 'system', 'billing', 'security'
    subject TEXT,
    body TEXT NOT NULL,
    body_html TEXT,
    data_json JSONB,                                 -- Structured data for deep linking, etc.
    action_url TEXT,                                 -- Deep link URL
    action_text VARCHAR(100),                        -- Button text
    grouping_key VARCHAR(100),                       -- For grouping related notifications
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    archived_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_notification_recipient_id ON notification(recipient_user_id);
CREATE INDEX idx_notification_template_id ON notification(template_id);
CREATE INDEX idx_notification_is_read ON notification(is_read);
CREATE INDEX idx_notification_created_at ON notification(created_at);
CREATE INDEX idx_notification_category ON notification(category);
CREATE INDEX idx_notification_grouping_key ON notification(grouping_key);

-- ============================================================================
-- NOTIFICATION_DELIVERY (Delivery tracking per channel)
-- ============================================================================
CREATE TABLE notification_delivery (
    id BIGSERIAL PRIMARY KEY,
    notification_id BIGINT NOT NULL REFERENCES notification(id) ON DELETE CASCADE,
    channel VARCHAR(30) NOT NULL,                    -- 'email', 'sms', 'push', 'in_app', 'webhook'
    provider VARCHAR(50),                            -- 'sendgrid', 'twilio', 'firebase', 'internal'
    provider_message_id VARCHAR(200),                -- External provider's ID
    recipient_address TEXT NOT NULL,                 -- Email, phone, device token
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'sent', 'delivered', 'failed', 'bounced', 'blocked', 'opened', 'clicked'
    sent_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    opened_at TIMESTAMPTZ,
    clicked_at TIMESTAMPTZ,
    failed_at TIMESTAMPTZ,
    failure_reason TEXT,
    failure_code VARCHAR(50),
    retry_count INTEGER NOT NULL DEFAULT 0,
    max_retries INTEGER NOT NULL DEFAULT 3,
    next_retry_at TIMESTAMPTZ,
    metadata JSONB,                                  -- Provider-specific response data
    cost NUMERIC(10, 6),                             -- Cost in USD
    currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notif_delivery_notification_id ON notification_delivery(notification_id);
CREATE INDEX idx_notif_delivery_channel ON notification_delivery(channel);
CREATE INDEX idx_notif_delivery_status ON notification_delivery(status);
CREATE INDEX idx_notif_delivery_provider_msg_id ON notification_delivery(provider_message_id);
CREATE INDEX idx_notif_delivery_next_retry ON notification_delivery(next_retry_at);

-- ============================================================================
-- COMMUNITY_POST
-- ============================================================================
CREATE TABLE community_post (
    id BIGSERIAL PRIMARY KEY,
    author_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    organisation_id BIGINT REFERENCES organisation.organisation(id) ON DELETE SET NULL,
    post_type VARCHAR(30) NOT NULL DEFAULT 'general', -- 'general', 'question', 'announcement', 'job_share', 'event', 'poll'
    title VARCHAR(200),
    content TEXT NOT NULL,
    content_html TEXT,
    language_id BIGINT REFERENCES master_data.language(id) ON DELETE SET NULL,
    tags JSONB,                                      -- Array of topic tags
    mentioned_users JSONB,                           -- Array of user_ids
    visibility VARCHAR(30) NOT NULL DEFAULT 'public', -- 'public', 'connections', 'organisation', 'private'
    status VARCHAR(30) NOT NULL DEFAULT 'published', -- 'draft', 'published', 'hidden', 'flagged', 'removed'
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    is_anonymous BOOLEAN NOT NULL DEFAULT FALSE,
    view_count INTEGER NOT NULL DEFAULT 0,
    reaction_count INTEGER NOT NULL DEFAULT 0,
    comment_count INTEGER NOT NULL DEFAULT 0,
    share_count INTEGER NOT NULL DEFAULT 0,
    last_activity_at TIMESTAMPTZ,
    published_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_community_post_author_id ON community_post(author_user_id);
CREATE INDEX idx_community_post_org_id ON community_post(organisation_id);
CREATE INDEX idx_community_post_status ON community_post(status);
CREATE INDEX idx_community_post_visibility ON community_post(visibility);
CREATE INDEX idx_community_post_published_at ON community_post(published_at);
CREATE INDEX idx_community_post_tags_gin ON community_post USING GIN(tags);

-- ============================================================================
-- COMMUNITY_POST_REACTION
-- ============================================================================
CREATE TABLE community_post_reaction (
    id BIGSERIAL PRIMARY KEY,
    post_id BIGINT NOT NULL REFERENCES community_post(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    reaction_type VARCHAR(30) NOT NULL,              -- 'like', 'love', 'celebrate', 'insightful', 'curious', 'support', 'funny'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_community_reaction_post_user_type UNIQUE (post_id, user_id, reaction_type)
);

CREATE INDEX idx_community_reaction_post_id ON community_post_reaction(post_id);
CREATE INDEX idx_community_reaction_user_id ON community_post_reaction(user_id);

-- ============================================================================
-- COMMUNITY_COMMENT
-- ============================================================================
CREATE TABLE community_comment (
    id BIGSERIAL PRIMARY KEY,
    post_id BIGINT NOT NULL REFERENCES community_post(id) ON DELETE CASCADE,
    parent_comment_id BIGINT REFERENCES community_comment(id) ON DELETE CASCADE,
    author_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    content_html TEXT,
    is_anonymous BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(30) NOT NULL DEFAULT 'published', -- 'published', 'hidden', 'flagged', 'removed'
    reaction_count INTEGER NOT NULL DEFAULT 0,
    reply_count INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_community_comment_post_id ON community_comment(post_id);
CREATE INDEX idx_community_comment_parent_id ON community_comment(parent_comment_id);
CREATE INDEX idx_community_comment_author_id ON community_comment(author_user_id);

-- ============================================================================
-- COMMUNITY_COMMENT_REACTION
-- ============================================================================
CREATE TABLE community_comment_reaction (
    id BIGSERIAL PRIMARY KEY,
    comment_id BIGINT NOT NULL REFERENCES community_comment(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    reaction_type VARCHAR(30) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_community_comment_reaction_comment_user_type UNIQUE (comment_id, user_id, reaction_type)
);

CREATE INDEX idx_community_comment_reaction_comment_id ON community_comment_reaction(comment_id);

-- ============================================================================
-- SUPPORT_TICKET
-- ============================================================================
CREATE TABLE support_ticket (
    id BIGSERIAL PRIMARY KEY,
    ticket_number VARCHAR(30) NOT NULL UNIQUE,       -- Auto-generated: TKT-YYYYMMDD-XXXX
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    organisation_id BIGINT REFERENCES organisation.organisation(id) ON DELETE SET NULL,
    category VARCHAR(50) NOT NULL,                   -- 'technical', 'billing', 'account', 'job_application', 'payment', 'verification', 'other'
    subcategory VARCHAR(50),
    subject VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    priority VARCHAR(20) NOT NULL DEFAULT 'medium',  -- 'low', 'medium', 'high', 'urgent'
    status VARCHAR(30) NOT NULL DEFAULT 'open',      -- 'open', 'in_progress', 'waiting_user', 'waiting_third_party', 'resolved', 'closed', 'reopened'
    source VARCHAR(30) DEFAULT 'web',                -- 'web', 'email', 'chat', 'phone', 'api'
    assigned_agent_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    assigned_team VARCHAR(50),
    sla_deadline TIMESTAMPTZ,
    first_response_at TIMESTAMPTZ,
    resolved_at TIMESTAMPTZ,
    closed_at TIMESTAMPTZ,
    resolution_summary TEXT,
    satisfaction_rating INTEGER CHECK (satisfaction_rating >= 1 AND satisfaction_rating <= 5),
    satisfaction_feedback TEXT,
    tags JSONB,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_support_ticket_user_id ON support_ticket(user_id);
CREATE INDEX idx_support_ticket_org_id ON support_ticket(organisation_id);
CREATE INDEX idx_support_ticket_status ON support_ticket(status);
CREATE INDEX idx_support_ticket_priority ON support_ticket(priority);
CREATE INDEX idx_support_ticket_assigned_agent ON support_ticket(assigned_agent_id);
CREATE INDEX idx_support_ticket_ticket_number ON support_ticket(ticket_number);

-- ============================================================================
-- SUPPORT_TICKET_MESSAGE
-- ============================================================================
CREATE TABLE support_ticket_message (
    id BIGSERIAL PRIMARY KEY,
    ticket_id BIGINT NOT NULL REFERENCES support_ticket(id) ON DELETE CASCADE,
    author_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    message_type VARCHAR(30) NOT NULL DEFAULT 'comment', -- 'comment', 'internal_note', 'system', 'resolution'
    content TEXT NOT NULL,
    content_html TEXT,
    attachments JSONB,                               -- Array of file references
    is_internal BOOLEAN NOT NULL DEFAULT FALSE,      -- Internal notes not visible to user
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_support_ticket_msg_ticket_id ON support_ticket_message(ticket_id);
CREATE INDEX idx_support_ticket_msg_author_id ON support_ticket_message(author_user_id);

-- ============================================================================
-- FAQ
-- ============================================================================
CREATE TABLE faq (
    id BIGSERIAL PRIMARY KEY,
    question TEXT NOT NULL,
    answer TEXT NOT NULL,
    answer_html TEXT,
    category VARCHAR(50) NOT NULL,
    subcategory VARCHAR(50),
    language_id BIGINT NOT NULL REFERENCES master_data.language(id) ON DELETE CASCADE,
    tags JSONB,
    view_count INTEGER NOT NULL DEFAULT 0,
    helpful_count INTEGER NOT NULL DEFAULT 0,
    not_helpful_count INTEGER NOT NULL DEFAULT 0,
    is_published BOOLEAN NOT NULL DEFAULT TRUE,
    is_featured BOOLEAN NOT NULL DEFAULT FALSE,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_faq_category ON faq(category);
CREATE INDEX idx_faq_language_id ON faq(language_id);
CREATE INDEX idx_faq_is_published ON faq(is_published);

-- ============================================================================
-- FAQ_TRANSLATION
-- ============================================================================
CREATE TABLE faq_translation (
    id BIGSERIAL PRIMARY KEY,
    faq_id BIGINT NOT NULL REFERENCES faq(id) ON DELETE CASCADE,
    language_id BIGINT NOT NULL REFERENCES master_data.language(id) ON DELETE CASCADE,
    question TEXT NOT NULL,
    answer TEXT NOT NULL,
    answer_html TEXT,
    is_approved BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_faq_translation_faq_lang UNIQUE (faq_id, language_id)
);

CREATE INDEX idx_faq_translation_faq_id ON faq_translation(faq_id);
CREATE INDEX idx_faq_translation_language_id ON faq_translation(language_id);

-- ============================================================================
-- REFERRAL_EVENT
-- ============================================================================
CREATE TABLE referral_event (
    id BIGSERIAL PRIMARY KEY,
    referral_id BIGINT NOT NULL REFERENCES profile.referral(id) ON DELETE CASCADE,
    event_type VARCHAR(50) NOT NULL,                 -- 'created', 'shared', 'clicked', 'signed_up', 'applied', 'hired', 'reward_issued', 'expired'
    actor_user_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_referral_event_referral_id ON referral_event(referral_id);
CREATE INDEX idx_referral_event_type ON referral_event(event_type);
CREATE INDEX idx_referral_event_created_at ON referral_event(created_at);

-- ============================================================================
-- NOTIFICATION_DIGEST (For batched deliveries)
-- ============================================================================
CREATE TABLE notification_digest (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    frequency VARCHAR(20) NOT NULL,                  -- 'hourly', 'daily', 'weekly'
    period_start TIMESTAMPTZ NOT NULL,
    period_end TIMESTAMPTZ NOT NULL,
    notification_ids BIGINT[] NOT NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'sent', 'failed'
    sent_at TIMESTAMPTZ,
    delivery_id BIGINT REFERENCES notification_delivery(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notif_digest_user_id ON notification_digest(user_id);
CREATE INDEX idx_notif_digest_status ON notification_digest(status);
CREATE INDEX idx_notif_digest_period ON notification_digest(period_start, period_end);

-- ============================================================================
-- VIEW: UNREAD_NOTIFICATION_COUNT
-- ============================================================================
CREATE OR REPLACE VIEW unread_notification_count AS
SELECT
    recipient_user_id,
    COUNT(*) AS unread_count,
    COUNT(*) FILTER (WHERE priority = 'urgent') AS urgent_count,
    COUNT(*) FILTER (WHERE priority = 'high') AS high_count,
    MAX(created_at) AS latest_notification_at
FROM notification
WHERE is_read = FALSE AND deleted_at IS NULL AND (expires_at IS NULL OR expires_at > NOW())
GROUP BY recipient_user_id;

-- ============================================================================
-- FUNCTION: CREATE_NOTIFICATION
-- ============================================================================
CREATE OR REPLACE FUNCTION create_notification(
    p_template_code VARCHAR(100),
    p_recipient_user_id BIGINT,
    p_actor_user_id BIGINT DEFAULT NULL,
    p_organisation_id BIGINT DEFAULT NULL,
    p_data_json JSONB DEFAULT '{}'::JSONB,
    p_action_url TEXT DEFAULT NULL,
    p_action_text VARCHAR(100) DEFAULT NULL,
    p_grouping_key VARCHAR(100) DEFAULT NULL,
    p_priority VARCHAR(20) DEFAULT 'normal',
    p_category VARCHAR(50) DEFAULT NULL
)
RETURNS BIGINT AS $$
DECLARE
    v_notification_id BIGINT;
    v_template RECORD;
    v_subject TEXT;
    v_body TEXT;
    v_body_html TEXT;
    v_language_id BIGINT;
BEGIN
    -- Get template
    SELECT nt.*, ntt.subject_template, ntt.body_template, ntt.body_html_template
    INTO v_template
    FROM notification_template nt
    LEFT JOIN notification_template_translation ntt
        ON ntt.template_id = nt.id
        AND ntt.language_id = (
            SELECT language_id FROM administration."user" WHERE id = p_recipient_user_id
        )
        AND ntt.is_approved
        AND ntt.deleted_at IS NULL
    WHERE nt.code = p_template_code
      AND nt.is_active
      AND nt.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Template not found: %', p_template_code;
    END IF;

    -- Render templates (simplified - real implementation would use a template engine)
    v_subject := v_template.subject_template;
    v_body := v_template.body_template;
    v_body_html := v_template.body_html_template;

    -- Simple variable substitution
    IF p_data_json IS NOT NULL THEN
        -- This is a placeholder; real implementation would use a proper template engine
        v_subject := COALESCE(v_subject, '');
        v_body := COALESCE(v_body, '');
        v_body_html := COALESCE(v_body_html, '');
    END IF;

    INSERT INTO notification (
        template_id, recipient_user_id, actor_user_id, organisation_id,
        priority, category, subject, body, body_html,
        data_json, action_url, action_text, grouping_key
    ) VALUES (
        v_template.id, p_recipient_user_id, p_actor_user_id, p_organisation_id,
        p_priority, p_category, v_subject, v_body, v_body_html,
        p_data_json, p_action_url, p_action_text, p_grouping_key
    ) RETURNING id INTO v_notification_id;

    RETURN v_notification_id;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: SEND_NOTIFICATION_DELIVERY
-- ============================================================================
CREATE OR REPLACE FUNCTION send_notification_delivery(
    p_notification_id BIGINT,
    p_channel VARCHAR(30),
    p_provider VARCHAR(50),
    p_recipient_address TEXT
)
RETURNS BIGINT AS $$
DECLARE
    v_delivery_id BIGINT;
BEGIN
    INSERT INTO notification_delivery (
        notification_id, channel, provider, recipient_address, status
    ) VALUES (
        p_notification_id, p_channel, p_provider, p_recipient_address, 'pending'
    ) RETURNING id INTO v_delivery_id;

    RETURN v_delivery_id;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- TRIGGER: UPDATE_POST_ACTIVITY
-- ============================================================================
CREATE OR REPLACE FUNCTION update_community_post_activity()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE', 'DELETE') THEN
        UPDATE community_post
        SET last_activity_at = NOW(),
            comment_count = (
                SELECT COUNT(*) FROM community_comment
                WHERE post_id = community_post.id AND deleted_at IS NULL
            ),
            reaction_count = (
                SELECT COUNT(*) FROM community_post_reaction
                WHERE post_id = community_post.id AND deleted_at IS NULL
            )
        WHERE id = COALESCE(NEW.post_id, OLD.post_id);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_post_activity
    AFTER INSERT OR UPDATE OR DELETE ON community_comment
    FOR EACH ROW EXECUTE FUNCTION update_community_post_activity();

CREATE TRIGGER trigger_update_post_reaction_activity
    AFTER INSERT OR UPDATE OR DELETE ON community_post_reaction
    FOR EACH ROW EXECUTE FUNCTION update_community_post_activity();