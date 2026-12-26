package main

// Change lists on the CLI (docs/architecture/roadmap-tree.md, "Change lists"):
// hand one in, and as a person decide on it or take it back.

import (
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"strconv"
	"strings"
)

func runRoadmapPropose(fs *flag.FlagSet, api *string, args []string) (bool, int) {
	summary := fs.String("summary", "", "what the list is for, in a sentence")
	file := fs.String("file", "-", "a JSON array of changes; - reads standard input")
	if err := fs.Parse(args); err != nil || fs.NArg() != 1 {
		fmt.Fprintln(os.Stderr, "usage: "+treeUsage["propose"])
		return true, 2
	}
	var raw []byte
	var err error
	if *file == "-" {
		raw, err = io.ReadAll(os.Stdin)
	} else {
		raw, err = os.ReadFile(*file)
	}
	if err == nil && !json.Valid(raw) {
		err = fmt.Errorf("the changes are not valid JSON")
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return true, 1
	}
	return printJSON(clientFromFlag(*api).ProposeChanges(fs.Arg(0), *summary, raw))
}

// runRoadmapDecide numbers the changes from 1, as the server's messages do.
func runRoadmapDecide(fs *flag.FlagSet, api *string, args []string) (bool, int) {
	accept := fs.String("accept", "", "the changes to make, counted from 1, as 1,3; or none")
	err := fs.Parse(args)
	places := []int{}
	if *accept != "none" {
		for _, v := range strings.Split(*accept, ",") {
			n, bad := strconv.Atoi(strings.TrimSpace(v))
			if bad != nil || n < 1 {
				err = fmt.Errorf("bad place")
			}
			places = append(places, n-1)
		}
	}
	if err != nil || fs.NArg() != 1 {
		fmt.Fprintln(os.Stderr, "usage: "+treeUsage["decide"])
		return true, 2
	}
	return printJSON(clientFromFlag(*api).DecideChanges(fs.Arg(0), places))
}
