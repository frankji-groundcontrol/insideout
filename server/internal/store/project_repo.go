package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ErrRepoTaken means another project already holds the repo being linked
// (rv4-COMP-05): a repo binds to one project at a time, so a second project is
// refused instead of sharing the first one's commit sync and webhook deliveries.
var ErrRepoTaken = errors.New("store: repository is already linked to another project")

// ErrRepoHeldOutOfReach is ErrRepoTaken for a holder the caller cannot read (a
// project of a workspace the caller is not in). It wraps ErrRepoTaken, so
// errors.Is(err, ErrRepoTaken) still holds, and it lets the API answer a
// stranger as it answers a repo GitHub does not show instead of confirming that
// the repo is linked somewhere on the instance: _projects_by_repo is SECURITY
// DEFINER and sees every workspace (rv4-FR-F199).
var ErrRepoHeldOutOfReach = fmt.Errorf("%w (held by a project the caller cannot read)", ErrRepoTaken)

// SetProjectRepo links (or clears) the GitHub repo a project syncs from.
// repoURL is the canonical URL (github.CanonicalRepoURL) or "" to clear; a repo
// another project already holds is refused with ErrRepoTaken. Clearing is
// always allowed and frees the repo.
func (s *Store) SetProjectRepo(ctx context.Context, actorID, projectID uuid.UUID, repoURL string) (*Project, error) {
	var p *Project
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePlanWriter(ctx, tx, projectID, actorID); err != nil {
			return err
		}
		if repoURL != "" {
			if err := claimRepo(ctx, tx, projectID, repoURL); err != nil {
				return err
			}
		}
		row := tx.QueryRow(ctx, `
			UPDATE insideout.projects SET repo_url = $2 WHERE id = $1 RETURNING `+projectColumns,
			projectID, repoURL,
		)
		var scanErr error
		if p, scanErr = scanProject(row); scanErr != nil {
			return scanErr
		}
		return markViewerFields(ctx, tx, p, actorID)
	})
	if err != nil {
		return nil, err
	}
	return p, nil
}

// claimRepo refuses repoURL when a project other than projectID holds it. The
// check and the UPDATE after it are one critical section per repo: an advisory
// lock keyed on the lower-cased URL is held to the end of the transaction, so
// two projects racing for one repo cannot both pass the check. The holder is
// whatever _projects_by_repo names, the same answer the webhook delivers by: the
// earliest project carrying the repo, with or without an owner (rv4-FR-F193).
//
// ponytail: a lock, not a UNIQUE index, because rows that predate the rule may
// already share a repo (migration 20261018180000) and an index would refuse to
// build over them. The cost is that the rule holds only for writers that go
// through here; SetProjectRepo is the only one.
func claimRepo(ctx context.Context, tx pgx.Tx, projectID uuid.UUID, repoURL string) error {
	if _, err := tx.Exec(ctx,
		`SELECT pg_advisory_xact_lock(hashtext('insideout.repo_binding'), hashtext(lower($1)))`, repoURL,
	); err != nil {
		return err
	}
	var holder uuid.UUID
	err := tx.QueryRow(ctx, `SELECT project_id FROM insideout._projects_by_repo($1)`, repoURL).Scan(&holder)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return err
	}
	if holder == projectID {
		return nil
	}
	// Under the caller's own RLS: a holder the caller can read is a conflict
	// they may be told about; one they cannot is not theirs to learn exists.
	var readable bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM insideout.projects WHERE id = $1)`, holder).Scan(&readable); err != nil {
		return err
	}
	if !readable {
		return ErrRepoHeldOutOfReach
	}
	return ErrRepoTaken
}

// ProjectRepoSync reads the linked repo URL and the last-synced commit SHA.
func (s *Store) ProjectRepoSync(ctx context.Context, actorID, projectID uuid.UUID) (repoURL, lastSHA string, err error) {
	err = s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePlanWriter(ctx, tx, projectID, actorID); err != nil {
			return err
		}
		return tx.QueryRow(ctx, `
			SELECT repo_url, COALESCE(meta->>'github_last_sha', '') FROM insideout.projects WHERE id = $1`,
			projectID,
		).Scan(&repoURL, &lastSHA)
	})
	return repoURL, lastSHA, err
}

// SyncedCommit is one commit as the timeline records it: its line, and when it
// was made (nil when GitHub did not say).
type SyncedCommit struct {
	Content     string
	CommittedAt *time.Time
}

// SyncRepoCommits appends synced GitHub commits to a project's progress
// timeline AND advances the sync cursor in ONE transaction. commits are
// inserted in the order given (caller orders them oldest-first so the
// timeline reads chronologically); newestSHA becomes the new cursor.
//
// Doing both in a single transaction is the fix for duplicate timeline
// entries: previously each commit was its own transaction followed by a
// separate cursor write, so a crash (or any error) between the inserts and
// the cursor advance left commits written with the cursor still behind them —
// and the next sync re-inserted the same commits. Now either the whole batch
// plus the cursor land, or nothing does, so a re-sync after a failure retries
// cleanly. The owner/admin check (requirePlanWriter) matches what
// ProjectRepoSync already enforced on the read side of the sync.
func (s *Store) SyncRepoCommits(ctx context.Context, actorID, projectID uuid.UUID, commits []SyncedCommit, newestSHA string) (int, error) {
	if len(commits) == 0 {
		return 0, nil // nothing new: leave the cursor exactly where it is
	}
	added := 0
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePlanWriter(ctx, tx, projectID, actorID); err != nil {
			return err
		}
		for _, c := range commits {
			if _, err := tx.Exec(ctx, `
				INSERT INTO insideout.project_updates (project_id, author_id, kind, content, committed_at)
				VALUES ($1, $2, 'progress', $3, $4)`,
				projectID, actorID, c.Content, c.CommittedAt,
			); err != nil {
				return err
			}
		}
		if _, err := tx.Exec(ctx, `
			UPDATE insideout.projects
			SET meta = jsonb_set(meta, '{github_last_sha}', to_jsonb($2::text))
			WHERE id = $1`,
			projectID, newestSHA,
		); err != nil {
			return err
		}
		added = len(commits)
		return nil
	})
	if err != nil {
		return 0, err
	}
	return added, nil
}
