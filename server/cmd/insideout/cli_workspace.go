package main

// Bootstrapping a workspace on the CLI: `insideout workspaces create`,
// `insideout join <workspace-code>` and `insideout projects create`
// (docs/plans/2026-08-25-agent-crud-tool-surface.md). Reading and editing a
// workspace or project runs in cli_project.go.

// runWorkspacesCreate is `insideout workspaces create --title T [--desc D]`.
func runWorkspacesCreate(args []string) (bool, int) {
	f, ok := parseWriteFlags("workspaces create", "insideout workspaces create --title T [--desc D]", args, "title", "desc")
	if !ok {
		return true, 2
	}
	if *f.title == "" {
		f.printUsage()
		return true, 2
	}
	return printJSON(clientFromFlag(*f.api).CreateWorkspace(*f.title, *f.desc))
}

// runJoin is `insideout join <workspace-code>`.
func runJoin(args []string) (bool, int) {
	f, ok := parseWriteFlags("join", "insideout join <workspace-code>", args)
	if !ok || !f.need(1) {
		return true, 2
	}
	return printJSON(clientFromFlag(*f.api).JoinWorkspace(f.positional[0]))
}

// runProjectsCreate is `insideout projects create --title T [--desc D] <workspace-id>`.
func runProjectsCreate(args []string) (bool, int) {
	f, ok := parseWriteFlags("projects create", "insideout projects create --title T [--desc D] <workspace-id>", args, "title", "desc")
	if !ok || !f.need(1) {
		return true, 2
	}
	if *f.title == "" {
		f.printUsage()
		return true, 2
	}
	return printJSON(clientFromFlag(*f.api).CreateProject(f.positional[0], *f.title, *f.desc))
}
