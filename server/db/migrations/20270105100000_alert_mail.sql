-- One email to a person who has not opened the app while something urgent
-- waits (docs/architecture/alerts.md). It holds numbers and a link, never the
-- words of others: nothing here proves that an address belongs to its account.

-- To whom and when an email last told of a message: when an urgent request goes
-- to somebody else, they get theirs.
ALTER TABLE insideout.notices ADD COLUMN mailed_to uuid, ADD COLUMN mailed_at timestamptz;

ALTER TABLE insideout.users
  ADD COLUMN mail_alerts boolean NOT NULL DEFAULT true,
  ADD COLUMN alert_mailed_at timestamptz;
GRANT SELECT (mail_alerts, alert_mailed_at) ON insideout.users TO insideout_app;

CREATE FUNCTION insideout._set_mail_alerts(p_on boolean) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  UPDATE insideout.users SET mail_alerts = p_on WHERE id = insideout.current_user_id()
$$;

-- Takes what is due, at most one email an hour for each person: messages that
-- lay unread for ten minutes, about pages the person can still open.
CREATE FUNCTION insideout._take_alert_mail()
RETURNS TABLE (user_id uuid, email text, urgent int, asked int, taken_at timestamptz)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  WITH due AS (
    SELECT n.id, n.user_id, n.kind
    FROM insideout.notices n JOIN insideout.users u ON u.id = n.user_id
    WHERE n.kind IN ('urgent', 'access_asked') AND n.read_at IS NULL AND n.closed_at IS NULL
      AND n.created_at BETWEEN now() - interval '7 days' AND now() - interval '10 minutes'
      AND n.mailed_to IS DISTINCT FROM n.user_id
      AND u.mail_alerts AND (u.alert_mailed_at IS NULL OR u.alert_mailed_at < now() - interval '1 hour')
      AND insideout._is_member(n.workspace_id, n.user_id)
      AND insideout._page_level(CASE WHEN n.node_id IS NOT NULL THEN 'task' WHEN n.prd_id IS NOT NULL THEN 'prd' ELSE 'project' END,
                                COALESCE(n.node_id, n.prd_id, n.project_id), n.user_id) >= 1
  ), people AS (
    -- The row lock and the repeated condition: two servers never send twice.
    UPDATE insideout.users u SET alert_mailed_at = now()
    WHERE u.id IN (SELECT d.user_id FROM due d) AND (u.alert_mailed_at IS NULL OR u.alert_mailed_at < now() - interval '1 hour')
    RETURNING u.id, u.email
  ), marked AS (
    UPDATE insideout.notices n SET mailed_to = n.user_id, mailed_at = now()
    FROM due d JOIN people p ON p.id = d.user_id WHERE n.id = d.id
    RETURNING n.user_id, n.kind
  )
  SELECT p.id, p.email, count(*) FILTER (WHERE m.kind = 'urgent')::int, count(*) FILTER (WHERE m.kind = 'access_asked')::int, now()
  FROM people p JOIN marked m ON m.user_id = p.id GROUP BY p.id, p.email
$$;

-- The email did not go out: its messages are due again, after the hour.
CREATE FUNCTION insideout._alert_mail_failed(p_user uuid, p_taken_at timestamptz) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  UPDATE insideout.notices SET mailed_to = NULL WHERE mailed_to = p_user AND mailed_at = p_taken_at
$$;

REVOKE EXECUTE ON FUNCTION insideout._set_mail_alerts(boolean), insideout._take_alert_mail(), insideout._alert_mail_failed(uuid, timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._set_mail_alerts(boolean), insideout._take_alert_mail(), insideout._alert_mail_failed(uuid, timestamptz) TO insideout_app;
