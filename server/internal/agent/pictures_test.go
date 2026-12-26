package agent

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// upload stores n pictures; the bytes of each are its number.
func (b browserWorld) upload(t *testing.T, n int) []uuid.UUID {
	t.Helper()
	ids := make([]uuid.UUID, n)
	for i := range ids {
		img, err := b.st.InsertAgentImage(context.Background(), b.user, b.conv, fmt.Append(nil, i), 1, 1)
		if err != nil {
			t.Fatal(err)
		}
		ids[i] = img.ID
	}
	return ids
}

func piPictures(text string, ids ...uuid.UUID) string {
	var images []string
	for _, id := range ids {
		images = append(images, fmt.Sprintf(`{"id":%q,"width":1,"height":1}`, id))
	}
	return fmt.Sprintf(`{"role":"user","content":[{"type":"text","text":%q}],"images":[%s]}`, text, strings.Join(images, ","))
}

// shownAs renders messages with the bytes of their pictures.
func shownAs(msgs []llm.Message) string {
	var out []string
	for _, m := range msgs {
		out = append(out, fmt.Sprintf("%s:%s%s", m.Role, m.Content, m.Images))
	}
	return strings.Join(out, "|")
}

func TestPictures_TheNewestFourReachAModelThatSees(t *testing.T) {
	stub := &historyRecorder{}
	b := newBrowserWorld(t, nil)
	b.c = New(b.st, stub, discardLog())
	b.c.SeesImages = true
	ids := b.upload(t, 6)
	b.post(piPictures("first", ids[0]), piPictures("three", ids[1:4]...), piPictures("", ids[4:]...))
	want := "user:first\n\n" + fmt.Sprintf(olderPictures, 1) + "[]|user:three\n\n" + fmt.Sprintf(olderPictures, 1) + "[2 3]|user:[4 5]"
	if len(stub.calls) != 1 || shownAs(stub.calls[0]) != want {
		t.Fatalf("the model got %v\nwant %q", stub.calls, want)
	}

	charged := b.messagesCharged(t)
	rec := b.post(piPictures("look", ids[0], uuid.New()))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), `"picture_gone"`) || b.messagesCharged(t) != charged {
		t.Fatalf("a picture that does not exist: %d %s", rec.Code, rec.Body)
	}
}

func TestPictures_AModelThatCannotSeeIsToldSo(t *testing.T) {
	stub := &historyRecorder{}
	b := newBrowserWorld(t, nil)
	b.c = New(b.st, stub, discardLog())
	b.post(piPictures("", b.upload(t, 2)...))
	if want := "user:" + fmt.Sprintf(unseenPictures, 2) + "[]"; len(stub.calls) != 1 || shownAs(stub.calls[0]) != want {
		t.Fatalf("the model got %v, want %q", stub.calls, want)
	}
}

func TestPictures_ThePhoneCoachSeesThoseOfItsChat(t *testing.T) {
	ctx := context.Background()
	stub := &historyRecorder{}
	b := newBrowserWorld(t, nil)
	b.c = New(b.st, stub, discardLog())
	ids := b.upload(t, 1)
	step := store.AgentStep{Role: "user", Payload: []byte(piPictures("", ids...)), Images: ids}
	if err := b.st.SaveAgentState(ctx, b.user, b.conv, 0, []store.AgentStep{step}, nil); err != nil {
		t.Fatal(err)
	}
	for _, sees := range []bool{true, false} {
		b.c.SeesImages = sees
		b.c.HandleMessage(httptest.NewRecorder(), httptest.NewRequest(http.MethodPost, "/", nil), b.conv.String(), b.user.String(), b.ws.String(), "What is it?")
	}
	if len(stub.calls) != 2 {
		t.Fatalf("%d model calls, want 2", len(stub.calls))
	}
	if got := shownAs(stub.calls[0]); got != "user:[0]|user:What is it?[]" {
		t.Errorf("a phone coach that sees got %q", got)
	}
	if got := shownAs(stub.calls[1]); !strings.HasPrefix(got, "user:"+fmt.Sprintf(unseenPictures, 1)+"[]|") {
		t.Errorf("a phone coach that cannot see got %q", got)
	}
}

func TestPackHistory_NamesPicturesItLeavesOut(t *testing.T) {
	old := store.AgentMessage{Role: "user", Content: "old", Images: []store.AgentImage{{ID: uuid.New()}}}
	h := packHistory(&store.ChatHistory{Messages: []store.AgentMessage{old, {Role: "user", Content: "new"}}}, 3)
	if h.dropped != 1 || len(h.sent) != 0 || !strings.Contains(h.msgs[0].Content, "- old [1 picture(s)]") {
		t.Fatalf("%+v", h)
	}
}

func TestPictures_TheCheckOfAnAnswerSeesThem(t *testing.T) {
	stub := &historyRecorder{}
	b := newBrowserWorld(t, nil)
	b.c = New(b.st, stub, discardLog())
	b.c.SeesImages = true
	b.post(piUser)
	check := func(id uuid.UUID) *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		body := fmt.Sprintf(`{"context":{"messages":[%s,%s]}}`, piSystem, piPictures("lines", id))
		b.c.HandleCheckStream(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)), b.conv, b.user)
		return rec
	}
	check(b.upload(t, 1)[0])
	if len(stub.calls) != 2 || shownAs(stub.calls[1]) != "user:lines[0]" {
		t.Fatalf("the check got %v", stub.calls)
	}
	if rec := check(uuid.New()); rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), `"picture_gone"`) {
		t.Fatalf("a picture that does not exist: %d %s", rec.Code, rec.Body)
	}
}
