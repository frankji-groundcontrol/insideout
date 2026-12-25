package api

import (
	"bytes"
	"errors"
	"fmt"
	"image"
	"image/jpeg"
	"image/png"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func jpegOf(t *testing.T, width, height int) string {
	t.Helper()
	var b bytes.Buffer
	if err := jpeg.Encode(&b, image.NewGray(image.Rect(0, 0, width, height)), nil); err != nil {
		t.Fatal(err)
	}
	return b.String()
}

// withSegment puts a marker segment straight after the start of a JPEG.
func withSegment(jpeg string, marker byte, body string) string {
	n := len(body) + 2
	return jpeg[:2] + string([]byte{0xFF, marker, byte(n >> 8), byte(n)}) + body + jpeg[2:]
}

func TestImageRoutes(t *testing.T) {
	w := newChatWorld(t)
	path := w.conv + "/images"
	photo := withSegment(jpegOf(t, 60, 40), 0xE1, "Exif\x00\x00GPS 31.2304 N 121.4737 E")
	if _, err := jpeg.Decode(strings.NewReader(photo)); err != nil {
		t.Fatalf("the test photo is broken: %v", err)
	}
	img := decodeAs[store.AgentImage](t, w.must(t, "upload", http.StatusCreated, http.MethodPost, path, photo))
	if img.Width != 60 || img.Height != 40 {
		t.Fatalf("uploaded as %+v", img)
	}

	r := httptest.NewRequest(http.MethodGet, path+"/"+img.ID.String(), nil)
	r.Header.Set("Authorization", "Bearer "+w.owner.token)
	rec := httptest.NewRecorder()
	w.h.ServeHTTP(rec, r)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "image/jpeg" || rec.Header().Get("Cache-Control") != "private, no-store" {
		t.Fatalf("download: %d %v", rec.Code, rec.Header())
	}
	if got, err := jpeg.DecodeConfig(rec.Body); err != nil || got.Width != 60 || strings.Contains(rec.Body.String(), "GPS") {
		t.Fatalf("the stored picture is %+v, %v, or still holds the location", got, err)
	}
	for _, who := range []routeUser{w.member, w.outsider} {
		code, body := w.call(who, http.MethodGet, path+"/"+img.ID.String(), "")
		expect(t, "someone else's download", code, body, http.StatusNotFound)
		code, body = w.call(who, http.MethodPost, path, photo)
		expect(t, "someone else's upload", code, body, http.StatusNotFound)
	}

	message := fmt.Sprintf(`{"after":0,"messages":[{"role":"user","content":[{"type":"text","text":""}],"images":[{"id":%q,"width":60,"height":40}]}]}`, img.ID)
	w.must(t, "send", http.StatusNoContent, http.MethodPost, w.conv+"/state", message)
	if body := w.must(t, "send again", http.StatusBadRequest, http.MethodPost, w.conv+"/state", strings.Replace(message, `"after":0`, `"after":1`, 1)); !strings.Contains(body, `"picture_gone"`) {
		t.Fatalf("sending a picture twice: %s", body)
	}
	got := decodeAs[[]messageView](t, w.must(t, "transcript", http.StatusOK, http.MethodGet, w.conv+"/messages", ""))
	if len(got) != 1 || len(got[0].Images) != 1 || got[0].Images[0] != img {
		t.Fatalf("transcript = %+v", got)
	}
	for _, sees := range []bool{false, true} {
		w.srv.cfg.AIImages = sees
		if c := decodeAs[conversationView](t, w.must(t, "chat", http.StatusOK, http.MethodGet, w.conv, "")); c.SeesImages != sees {
			t.Errorf("seesImages = %v, want %v", c.SeesImages, sees)
		}
	}
}

func TestImageUpload_Refusals(t *testing.T) {
	w := newChatWorld(t)
	var renamed bytes.Buffer
	if err := png.Encode(&renamed, image.NewGray(image.Rect(0, 0, 9, 9))); err != nil {
		t.Fatal(err)
	}
	small := jpegOf(t, 9, 9)
	for name, tc := range map[string]struct {
		body, code string
		status     int
	}{
		"a renamed PNG":     {renamed.String(), "picture_unreadable", http.StatusUnsupportedMediaType},
		"nothing":           {"", "picture_unreadable", http.StatusUnsupportedMediaType},
		"half a JPEG":       {small[:len(small)/2], "picture_unreadable", http.StatusUnsupportedMediaType},
		"countless scans":   {small[:len(small)-2] + strings.Repeat("\xFF\xDA", maxPictureScans), "picture_unreadable", http.StatusUnsupportedMediaType},
		"10000 pixels wide": {jpegOf(t, 10_000, 1), "picture_too_big", http.StatusRequestEntityTooLarge},
		"over 1 MiB":        {small + strings.Repeat("x", 1<<20), "picture_too_big", http.StatusRequestEntityTooLarge},
	} {
		body := w.must(t, name, tc.status, http.MethodPost, w.conv+"/images", tc.body)
		if !strings.Contains(body, `"`+tc.code+`"`) {
			t.Errorf("%s: %s, want the code %s", name, body, tc.code)
		}
	}
}

// Noise at a low quality fits the upload and no longer fits when written anew.
func TestCleanJPEG_ThatGrowsPastTheLimit(t *testing.T) {
	noise := image.NewGray(image.Rect(0, 0, maxPictureSide, maxPictureSide))
	for i := range noise.Pix {
		noise.Pix[i] = byte(rand.IntN(256))
	}
	var b bytes.Buffer
	if err := jpeg.Encode(&b, noise, &jpeg.Options{Quality: 5}); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err := cleanJPEG(b.Bytes()); !errors.Is(err, errPictureTooBig) {
		t.Fatalf("err = %v, want errPictureTooBig", err)
	}
}
