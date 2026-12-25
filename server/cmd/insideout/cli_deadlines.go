package main

// Due dates on the CLI (docs/architecture/roadmap-tree.md, "Deadlines"): every
// unfinished task the caller manages, and one side's answer on a date.

import (
	"flag"
	"fmt"
	"os"

	"github.com/frankji-groundcontrol/insideout/server/internal/apiclient"
)

const deadlinesUsage = "insideout deadlines [--workspace id] [--project id] [--person user-id|me] [--due late|soon|week|later|none]"

func runDeadlinesCommand(args []string) (bool, int) {
	fs := flag.NewFlagSet("deadlines", flag.ContinueOnError)
	api := apiFlag(fs)
	var q apiclient.DeadlineQuery
	fs.StringVar(&q.Workspace, "workspace", "", "only this workspace")
	fs.StringVar(&q.Project, "project", "", "only this project")
	fs.StringVar(&q.Person, "person", "", "only what this person is in charge of: a user id, or me")
	fs.StringVar(&q.Due, "due", "", "only late, soon (today or tomorrow), week, later, or none (no date)")
	if err := fs.Parse(args); err != nil || fs.NArg() != 0 {
		fmt.Fprintln(os.Stderr, "usage: "+deadlinesUsage)
		return true, 2
	}
	return printJSON(clientFromFlag(*api).Deadlines(q))
}

// runRoadmapDeadline is `roadmap deadline`: agree to a node's date, suggest
// another, or accept or decline the suggested one.
func runRoadmapDeadline(fs *flag.FlagSet, api *string, args []string) (bool, int) {
	answer := fs.String("answer", "", "agree|suggest|accept|decline")
	date := fs.String("date", "", "the day you answer, or suggest: YYYY-MM-DD")
	note := fs.String("note", "", "why, for a suggestion (at most 500 characters)")
	if err := fs.Parse(args); err != nil || fs.NArg() != 1 || *answer == "" || *date == "" {
		fmt.Fprintln(os.Stderr, "usage: "+treeUsage["deadline"])
		return true, 2
	}
	return printJSON(clientFromFlag(*api).AnswerDeadline(fs.Arg(0), *answer, *date, *note))
}
