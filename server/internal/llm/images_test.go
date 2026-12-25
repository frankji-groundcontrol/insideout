package llm

import (
	"encoding/json"
	"testing"
)

func TestPicturesInBothWireFormats(t *testing.T) {
	msgs := []Message{
		{Role: RoleUser, Content: "look", Images: [][]byte{[]byte("one"), []byte("two")}},
		{Role: RoleUser, Images: [][]byte{[]byte("one")}},
		{Role: RoleUser, Content: "plain"},
	}
	for name, tc := range map[string]struct {
		in   any
		want string
	}{
		"responses": {toResponsesInput(msgs, ""), `[{"content":[{"image_url":"data:image/jpeg;base64,b25l","type":"input_image"},{"image_url":"data:image/jpeg;base64,dHdv","type":"input_image"},{"text":"look","type":"input_text"}],"role":"user"},` +
			`{"content":[{"image_url":"data:image/jpeg;base64,b25l","type":"input_image"}],"role":"user"},{"content":"plain","role":"user"}]`},
		"anthropic": {toAnthropicMessages(msgs), `[{"role":"user","content":[{"type":"image","source":{"type":"base64","media_type":"image/jpeg","data":"b25l"}},{"type":"image","source":{"type":"base64","media_type":"image/jpeg","data":"dHdv"}},{"type":"text","text":"look"}]},` +
			`{"role":"user","content":[{"type":"image","source":{"type":"base64","media_type":"image/jpeg","data":"b25l"}}]},{"role":"user","content":[{"type":"text","text":"plain"}]}]`},
	} {
		if got, err := json.Marshal(tc.in); err != nil || string(got) != tc.want {
			t.Errorf("%s:\n got %s\nwant %s (%v)", name, got, tc.want, err)
		}
	}
}
