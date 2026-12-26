package main

// The flag types the write verbs share, and writeFlags, the flags of the idea,
// PRD-edit, evidence and workspace verbs. Each verb names the ones it reads:
// any other is refused, so no text a caller passes is thrown away in silence.

import (
	"flag"
	"fmt"
	"os"
	"slices"
	"strings"
)

// stringList is a repeatable string flag (--section k=v --section k2=v2).
type stringList []string

func (s *stringList) String() string { return strings.Join(*s, ", ") }
func (s *stringList) Set(v string) error {
	*s = append(*s, v)
	return nil
}

// multiFlag collects repeated string flags.
type multiFlag []string

func (m *multiFlag) String() string     { return "" }
func (m *multiFlag) Set(v string) error { *m = append(*m, v); return nil }

// writeFlags is a parsed write-verb command line; a flag the verb does not
// take stays empty.
type writeFlags struct {
	usage                                     string
	api, title, content, desc, status, reason *string
	sections                                  stringList
	positional                                []string
}

// parseWriteFlags parses args under the flag set named verb, which takes --api
// and the flags in takes; false means the flags did not parse: the usage is
// printed and the verb exits 2.
func parseWriteFlags(verb, usage string, args []string, takes ...string) (*writeFlags, bool) {
	fs := flag.NewFlagSet(verb, flag.ContinueOnError)
	f := &writeFlags{usage: usage, api: apiFlag(fs)}
	text := func(name, help string) *string {
		if !slices.Contains(takes, name) {
			return new(string)
		}
		return fs.String(name, "", help)
	}
	f.title = text("title", "title")
	f.content = text("content", "the idea's body")
	f.desc = text("desc", "description")
	f.status = text("status", "draft|reviewing|approved|rejected, applied after the edits; "+prdStatusOrder)
	f.reason = text("reason", "why it is rejected, with --status rejected; the author reads it")
	if slices.Contains(takes, "section") {
		fs.Var(&f.sections, "section", "section key=value (repeatable)")
	}
	if err := fs.Parse(args); err != nil {
		f.printUsage()
		return nil, false
	}
	f.positional = fs.Args()
	return f, true
}

// need reports whether the verb got n positional arguments, printing its
// usage line when it did not.
func (f *writeFlags) need(n int) bool {
	if len(f.positional) != n {
		f.printUsage()
		return false
	}
	return true
}

func (f *writeFlags) printUsage() { fmt.Fprintln(os.Stderr, "usage: "+f.usage) }
