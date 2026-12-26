package main

// What waits for the caller on the CLI (docs/architecture/alerts.md).

import (
	"flag"
	"fmt"
	"os"
)

const alertsUsage = "insideout alerts | insideout alerts read <alert-id>|late|quiet"

// runDueCommand runs the two reads of what is due from the caller.
func runDueCommand(cmd string, args []string) (bool, int) {
	if cmd == "alerts" {
		return runAlertsCommand(args)
	}
	return runDeadlinesCommand(args)
}

func runAlertsCommand(args []string) (bool, int) {
	read := len(args) > 0 && args[0] == "read"
	if read {
		args = args[1:]
	}
	fs := flag.NewFlagSet("alerts", flag.ContinueOnError)
	api := apiFlag(fs)
	if err := fs.Parse(args); err != nil || (read && fs.NArg() != 1) || (!read && fs.NArg() != 0) {
		fmt.Fprintln(os.Stderr, "usage: "+alertsUsage)
		return true, 2
	}
	c := clientFromFlag(*api)
	if read {
		return printJSON(c.ReadAlert(fs.Arg(0)))
	}
	return printJSON(c.Alerts())
}

// runRoadmapUrgent is `roadmap urgent`: ask the person in charge of a node to
// look at it now, or take that back.
func runRoadmapUrgent(fs *flag.FlagSet, api *string, args []string) (bool, int) {
	reason := fs.String("reason", "", "why it is urgent (at most 500 characters)")
	withdraw := fs.Bool("withdraw", false, "take your open request back")
	if err := fs.Parse(args); err != nil || fs.NArg() != 1 || (*reason == "") != *withdraw {
		fmt.Fprintln(os.Stderr, "usage: "+treeUsage["urgent"])
		return true, 2
	}
	c := clientFromFlag(*api)
	if *withdraw {
		if err := c.WithdrawUrgent(fs.Arg(0)); err != nil {
			fmt.Fprintln(os.Stderr, err)
			return true, 1
		}
		fmt.Println("withdrawn")
		return true, 0
	}
	return printJSON(c.AskUrgently(fs.Arg(0), *reason))
}
