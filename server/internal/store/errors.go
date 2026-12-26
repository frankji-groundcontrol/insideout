package store

import "errors"

// Sentinel errors the api layer maps to HTTP status codes. Keeping these
// in store (not api) lets store functions be the single source of truth
// for "does this satisfy the authorization checklist" per
// docs/plans/2026-07-20-go-rewrite/01-database.md §5.
var (
	ErrNotFound   = errors.New("not found")
	ErrConflict   = errors.New("conflict")
	ErrForbidden  = errors.New("forbidden")
	ErrValidation = errors.New("validation")
	// ErrInvalidTransition: a roadmap node status move outside the legal
	// machine (e.g. pending straight to done).
	ErrInvalidTransition = errors.New("invalid status transition")
	// ErrChangePlace: a decision names a change the list does not have.
	ErrChangePlace = errors.New("there is no change")
	// ErrChatFull: a coach chat already holds all the steps it may keep.
	ErrChatFull = errors.New("chat full")
	// ErrSectionChanged: a PRD section no longer holds the text an undo would replace.
	ErrSectionChanged = errors.New("section changed")
	// ErrPrdChanged: a PRD is no longer as the person who decides about it read it.
	ErrPrdChanged = errors.New("prd changed")
	// ErrPrdApproved: the change would end a PRD's approval, and nobody agreed to that.
	ErrPrdApproved = errors.New("prd approved")
	// ErrPictureQuota: the person's pictures already take all the space they may.
	ErrPictureQuota = errors.New("picture quota")
	// ErrPictureGone: a message names a picture that is not there to be sent.
	ErrPictureGone = errors.New("picture gone")
)
