package store

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// AlertMail is one email that is due: how many messages of each kind wait.
type AlertMail struct {
	UserID        uuid.UUID
	Email         string
	Urgent, Asked int
	TakenAt       time.Time
}

// TakeAlertMail returns the emails that are due and marks them as sent, so
// each goes out once whoever asks. It acts for nobody signed in.
func (s *Store) TakeAlertMail(ctx context.Context) ([]AlertMail, error) {
	rows, err := s.Pool.Query(ctx, `SELECT user_id, email, urgent, asked, taken_at FROM insideout._take_alert_mail()`)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[AlertMail])
}

// AlertMailFailed puts the messages of an email that did not go out back.
func (s *Store) AlertMailFailed(ctx context.Context, m AlertMail) error {
	_, err := s.Pool.Exec(ctx, `SELECT insideout._alert_mail_failed($1, $2)`, m.UserID, m.TakenAt)
	return err
}
