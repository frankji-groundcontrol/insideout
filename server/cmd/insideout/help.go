package main

// `insideout help`, `insideout version` and the unknown-verb answer. They
// run before config.Load(): the first thing a new user types
// (insideout --help) must not meet "DATABASE_URL is required" (rv4-USER-02,
// FULL-03, PM-04). The listing comes from the cliVerbs table in cli_verbs.go.

import (
	"fmt"
	"io"
	"os"
	"regexp"
	"slices"
)

// runFrontDoor answers help, version and unknown verbs. handled=false means
// "go on": no verb is the API server (the container runs `/insideout` bare),
// and the server verbs (migrate, seed, promote-admin) are run by main() once
// it has loaded config.
func runFrontDoor(args []string, stdout, stderr io.Writer) (handled bool, exitCode int) {
	if len(args) == 0 {
		return false, 0
	}
	switch args[0] {
	case "help", "-h", "--help":
		printHelp(stdout)
		return true, 0
	case "version", "--version":
		fmt.Fprintln(stdout, "insideout", version)
		return true, 0
	}
	for _, v := range cliVerbs {
		if v.group == groupServer && v.name == args[0] {
			return false, 0
		}
	}
	fmt.Fprintf(stderr, "insideout: unknown command %q\nrun `insideout help` for the list of commands\n", args[0])
	return true, 2
}

func printHelp(w io.Writer) {
	fmt.Fprint(w, "insideout - track projects, capture ideas, refine them into PRDs\n\n"+
		"Usage:\n  insideout                run the API server\n  insideout <command> [args]\n")
	group := ""
	for _, v := range cliVerbs {
		if v.group != group {
			group = v.group
			fmt.Fprintf(w, "\n%s:\n", group)
		}
		fmt.Fprintf(w, "  %-16s %s\n", v.name, v.summary)
	}
	fmt.Fprint(w, "\nClient commands talk to --api, INSIDEOUT_API, the saved `insideout login`'s server, or the hosted API,\n"+
		"with INSIDEOUT_TOKEN or the saved login's token. Flags go before ids;\n"+
		"`insideout <command> --help` prints the command's flags and usage.\n")
}

func isHelp(arg string) bool { return arg == "-h" || arg == "-help" || arg == "--help" }

// groupVerbs are the verbs that take a second word, such as `prd update`.
var groupVerbs = []string{"account", "alerts", "evidence", "idea", "member", "prd", "profile", "project", "projects",
	"proposal", "roadmap", "update", "workspace", "workspaces"}

// subVerb tells the second word of a verb from an id or a flag.
var subVerb = regexp.MustCompile(`^[a-z][a-z-]*$`)

// runVerbHelp answers a command line that ends in --help with the verb's
// summary, flags and usage on stdout; nothing is sent or run. An id or a flag
// before --help is left out: behind an id, --help would read as one more id.
func runVerbHelp(args []string) bool {
	n := len(args)
	if n < 2 || !isHelp(args[n-1]) {
		return false
	}
	at := slices.IndexFunc(cliVerbs, func(v cliVerb) bool { return v.name == args[0] })
	if at < 0 {
		return false // runFrontDoor says the command is unknown
	}
	verb := args[:1:1]
	if n > 2 && slices.Contains(groupVerbs, args[0]) && subVerb.MatchString(args[1]) {
		verb = args[:2:2]
	} else {
		fmt.Printf("insideout %s: %s\n", args[0], cliVerbs[at].summary)
	}
	if cliVerbs[at].group == groupServer || args[0] == "health" {
		return true // no flags to print, and running them would act
	}
	stderr := os.Stderr
	os.Stderr = os.Stdout // where every verb prints its usage
	defer func() { os.Stderr = stderr }()
	runClientCommand(append(verb, "-h"))
	return true
}
