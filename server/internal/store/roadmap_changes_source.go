package store

import (
	"context"
	"errors"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// checkSource refuses a source that cannot be read, or a quote that is not in
// the PRD section it names, as committed or as written now.
func (r changeRun) checkSource(ctx context.Context, src ChangeSource) error {
	quote := foldQuote(src.Quote)
	switch src.Kind {
	case "said":
		return r.checkSaid(ctx, quote)
	case "task":
		if _, err := uuid.Parse(src.TaskID); err != nil {
			return ErrChangeSource
		}
		_, err := r.task(ctx, src.TaskID)
		if errors.Is(err, ErrNotFound) {
			return ErrChangeSource
		}
		return err
	case "prd":
	default:
		return ErrChangeSource
	}
	prd, err := uuid.Parse(src.PrdID)
	if (err != nil && src.PrdID != "") || quote == "" || !slices.Contains(PrdSectionKeys, src.Section) {
		return ErrChangeSource
	}
	var text string
	err = r.tx.QueryRow(ctx, `
		SELECT concat_ws(E'\n', p.sections->>$3, (SELECT rev.sections->>$3 FROM insideout.prd_commits c
		       JOIN insideout.prd_revisions rev ON rev.prd_id = c.prd_id AND rev.revision = c.revision
		       WHERE c.prd_id = p.id ORDER BY c.revision DESC LIMIT 1))
		FROM insideout.prds p JOIN insideout.projects pr ON pr.id = $1 AND pr.workspace_id = p.workspace_id
		WHERE p.id = COALESCE(NULLIF($2, '00000000-0000-0000-0000-000000000000'::uuid),
		      (SELECT id FROM insideout.prds WHERE project_id = $1 ORDER BY created_at DESC LIMIT 1))`,
		r.projectID, prd, src.Section).Scan(&text)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && !strings.Contains(foldQuote(text), quote)) {
		return ErrChangeSource
	}
	return err
}

// foldQuote drops what a quote may differ in: case, spacing and emphasis.
func foldQuote(s string) string {
	return strings.Join(strings.Fields(strings.ToLower(strings.NewReplacer("*", "", "_", "", "`", "").Replace(s))), " ")
}

// checkSaid refuses words the person did not write in the chat the list came
// from. Without one there is nothing to look them up in.
func (r changeRun) checkSaid(ctx context.Context, quote string) error {
	if quote == "" {
		return ErrChangeSource
	}
	if r.chat == nil {
		return nil
	}
	rows, err := r.tx.Query(ctx, `SELECT content FROM insideout.agent_messages WHERE conversation_id = $1 AND role = 'user'`, r.chat)
	if err != nil {
		return err
	}
	said, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return err
	}
	for _, m := range said {
		if quoteIn(quote, foldQuote(m)) {
			return nil
		}
	}
	return ErrChangeSource
}

// quoteIn says whether folded text holds the folded quote. A single character
// counts only as the whole message.
func quoteIn(quote, text string) bool {
	return text == quote || (utf8.RuneCountInString(quote) > 1 && strings.Contains(text, quote))
}
