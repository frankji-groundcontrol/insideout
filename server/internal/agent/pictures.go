package agent

import (
	"context"
	"errors"
	"fmt"
	"net/http"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// maxPictures is how many pictures one model call carries: the newest.
const maxPictures = 4

// What stands in a message for the pictures the model does not get.
const (
	unseenPictures = "[The person attached %d picture(s). You cannot see pictures. Say so once and ask them to describe what matters. Never guess what is in them.]"
	olderPictures  = "[%d picture(s) sent here earlier, no longer shown to you. If you need one, ask the person to send it again. Never guess what is in it.]"
)

// sentPictures are the pictures that belong to each message of a call, by its index.
type sentPictures map[int][]uuid.UUID

// addPictures puts the pictures into a browser's model call. On false it has answered.
func (c *Coach) addPictures(w http.ResponseWriter, r *http.Request, userID, conversationID uuid.UUID, call *browserCall) bool {
	err := c.showPictures(r.Context(), userID, conversationID, call.msgs, call.sent)
	switch {
	case errors.Is(err, store.ErrPictureGone):
		httpx.WriteError(w, http.StatusBadRequest, "a picture is no longer there; attach it again", "picture_gone", nil)
	case err != nil:
		c.log.Error("load pictures", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
	}
	return err == nil
}

// showPictures puts the newest pictures into msgs, and a line in place of the
// others, or of all when the model cannot see. store.ErrPictureGone means one
// does not exist: it was never sent, and expired or was made up.
func (c *Coach) showPictures(ctx context.Context, userID, conversationID uuid.UUID, msgs []llm.Message, sent sentPictures) error {
	say := func(i int, line string, n int) {
		if n == 0 {
			return
		}
		if msgs[i].Content != "" {
			msgs[i].Content += "\n\n"
		}
		msgs[i].Content += fmt.Sprintf(line, n)
	}
	var shown []uuid.UUID
	for i := len(msgs) - 1; i >= 0; i-- {
		if !c.SeesImages {
			say(i, unseenPictures, len(sent[i]))
			continue
		}
		older := max(0, len(shown)+len(sent[i])-maxPictures)
		say(i, olderPictures, older)
		sent[i] = sent[i][older:]
		shown = append(shown, sent[i]...)
	}
	if len(shown) == 0 {
		return nil
	}
	data, err := c.store.GetAgentImages(ctx, userID, conversationID, shown)
	if err != nil {
		return err
	}
	for i := range msgs {
		for _, id := range sent[i] {
			if data[id] == nil {
				return store.ErrPictureGone
			}
			msgs[i].Images = append(msgs[i].Images, data[id])
		}
	}
	return nil
}
