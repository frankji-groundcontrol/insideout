package api

import (
	"errors"
	"net/http"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// errMsgs is what one handler says for each store error it expects. A store
// error it leaves out answers with the default message in storeErrors.
type errMsgs map[error]string

type storeError struct {
	err    error
	status int
	code   string
	msg    string
}

// storeErrors maps the store's errors to a status, a code and a default
// message, once for every handler (rv5-STRS-11). Wrapped errors come before
// the sentinels they wrap, since errors.Is matches both. An empty code is the
// status's own name; an empty message is the error's own text.
var storeErrors = []storeError{
	{store.ErrHandoverNeedsAdmin, http.StatusForbidden, "handover_needs_admin",
		"only a workspace admin can give the project to someone else or leave it without an owner"},
	{store.ErrOwnerNotMember, http.StatusBadRequest, "owner_not_member", "the new owner must be a member of this workspace"},
	{store.ErrWorkspaceOwner, http.StatusConflict, "workspace_owner", "the workspace owner hands the workspace over first"},
	{store.ErrGranteeNotMember, http.StatusBadRequest, "grantee_not_member", "a page is shared with members of its workspace"},
	{store.ErrHiddenTasks, http.StatusConflict, "restricted_tasks", "this branch holds tasks you cannot open; ask a manager to delete it"},
	{store.ErrDeadlineSuggest, http.StatusConflict, "deadline_suggest", "this date is not yours alone to move; suggest another one"},
	{store.ErrDeadlineReason, http.StatusBadRequest, "deadline_reason", "this date was agreed; say why it moves in deadlineReason"},
	{store.ErrDeadlineChanged, http.StatusConflict, "deadline_changed", "the date is not the one you answered; read it again"},
	{store.ErrNodeChanged, http.StatusConflict, "node_changed", "someone else changed this text since you read it; read the task again"},
	{store.ErrChangeSource, http.StatusConflict, "change_source", store.ErrChangeSource.Error()},
	{store.ErrChangeRef, http.StatusConflict, "change_ref", store.ErrChangeRef.Error()},
	{store.ErrChangeStale, http.StatusConflict, "change_stale", store.ErrChangeStale.Error()},
	{store.ErrChangeNothing, http.StatusConflict, "change_nothing", store.ErrChangeNothing.Error()},
	{store.ErrChangeHolds, http.StatusConflict, "change_holds", store.ErrChangeHolds.Error()},
	{store.ErrChangePlace, http.StatusBadRequest, "change_place", ""},
	{store.ErrChangesDecided, http.StatusConflict, "changes_decided", store.ErrChangesDecided.Error()},
	{store.ErrChangesNotUndoable, http.StatusConflict, "changes_not_undoable", store.ErrChangesNotUndoable.Error()},
	{store.ErrUrgentOwn, http.StatusBadRequest, "urgent_own", store.ErrUrgentOwn.Error()},
	{store.ErrUrgentOpen, http.StatusConflict, "urgent_open", store.ErrUrgentOpen.Error()},
	{store.ErrUrgentFinished, http.StatusConflict, "urgent_finished", store.ErrUrgentFinished.Error()},
	{store.ErrUrgentLimit, http.StatusTooManyRequests, "urgent_limit", store.ErrUrgentLimit.Error()},
	{store.ErrNoticeChanged, http.StatusConflict, "notice_changed", store.ErrNoticeChanged.Error()},
	{store.ErrPrdLink, http.StatusBadRequest, "prd_link", "prdSection must be a section of a PRD in this workspace that you can open"},
	{store.ErrInvalidTransition, http.StatusBadRequest, "invalid_transition", ""},
	{store.ErrRepoTaken, http.StatusConflict, "github_repo_already_linked", "this repository is already linked to another project"},
	{store.ErrDependencySelf, http.StatusBadRequest, "dependency_self", "a node cannot depend on itself"},
	{store.ErrDependencyInTree, http.StatusConflict, "dependency_in_tree", "a node cannot depend on its own ancestor or descendant"},
	{store.ErrDependencyCycle, http.StatusConflict, "dependency_cycle", "this dependency would close a cycle"},
	{store.ErrChatFull, http.StatusBadRequest, "conversation_full", "this conversation is full; start a new one"},
	{store.ErrSectionChanged, http.StatusConflict, "section_changed", "this section was changed since; nothing was undone"},
	{store.ErrPrdChanged, http.StatusConflict, "prd_changed", "this PRD changed after you read it; read it again, then decide"},
	{store.ErrPrdApproved, http.StatusConflict, "prd_approved", "this PRD is approved; a change sets it back to draft, so ask the person first and send endApproval"},
	{store.ErrPrdPlace, http.StatusBadRequest, "prd_place", "a PRD moves to a project of its own workspace"},
	{store.ErrPictureQuota, http.StatusConflict, "picture_quota", "your pictures take all the space they may; delete an old chat to free some"},
	{store.ErrPictureGone, http.StatusBadRequest, "picture_gone", "a picture is no longer there; attach it again"},
	{store.ErrNotFound, http.StatusNotFound, "", "not found"},
	{store.ErrForbidden, http.StatusForbidden, "", "you may not do this"},
	{store.ErrConflict, http.StatusConflict, "", "conflict"},
	{store.ErrValidation, http.StatusBadRequest, "", "invalid request"},
}

// storeErrorFor finds what answers err: false, with a plain 500, for one that
// is not the store's.
func storeErrorFor(err error) (storeError, bool) {
	for _, e := range storeErrors {
		if errors.Is(err, e.err) {
			if e.msg == "" {
				e.msg = err.Error()
			}
			return e, true
		}
	}
	return storeError{err: err, status: http.StatusInternalServerError, msg: "internal error"}, false
}

// isStoreError reports whether writeStoreError has a status for err, for a
// handler whose call can fail in the store or elsewhere.
func isStoreError(err error) bool {
	_, known := storeErrorFor(err)
	return known
}

// writeStoreError answers err from a store call: a known store error with its
// status, code and message, anything else with a logged 500 under op.
func (s *Server) writeStoreError(w http.ResponseWriter, op string, err error, msgs errMsgs) {
	e, known := storeErrorFor(err)
	if !known {
		s.log.Error(op, "error", err)
	} else if msg := msgs[e.err]; msg != "" {
		e.msg = msg
	}
	httpx.WriteError(w, e.status, e.msg, e.code, nil)
}
