package api

import (
	"strings"
	"testing"
)

// A person's agent may learn who can be put in charge, not how to reach them.
func TestAnAgentReadsMembersWithoutTheirAddresses(t *testing.T) {
	w := newTreeWorld(t)
	agent := w.owner
	agent.token = agentTokenFor(t, w.owner.ID)
	path := w.ws() + "/members"
	if body := w.must(t, w.owner, "GET", path, "", 200); !strings.Contains(body, "@") {
		t.Fatalf("a person sees the addresses: %s", body)
	}
	body := w.must(t, agent, "GET", path, "", 200)
	if strings.Contains(body, "@") || !strings.Contains(body, w.owner.ID.String()) {
		t.Errorf("an agent got %s", body)
	}
}
