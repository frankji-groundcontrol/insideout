package store

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// Node views as a reader gets them: display names, the actor's CanWrite and
// the roll-up over the leaves below (rv5-TREEB-03, TREEB-08), which one query
// reads however many nodes there are, tasks the actor cannot see included.

func treeNode(id uuid.UUID, parentID *uuid.UUID, status string, deadline *time.Time) roadmaptime.TreeNode {
	t := roadmaptime.TreeNode{ID: id.String(), Status: status, Deadline: deadline}
	if parentID != nil {
		t.ParentID = parentID.String()
	}
	return t
}

// readNodeViewsTx reads the given nodes, in the given order, as the actor sees
// them inside the caller's transaction, each with its roll-up. After a write
// CanWrite is computed, not assumed: handing back the node you were handed
// leaves you without the right to write it. ErrNotFound when one is missing.
func readNodeViewsTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, ids []uuid.UUID) ([]RoadmapNode, error) {
	rows, err := tx.Query(ctx, nodeViewSelect()+` WHERE n.id = ANY($2)`, actorID, ids)
	if err != nil {
		return nil, err
	}
	byID := map[uuid.UUID]RoadmapNode{}
	for rows.Next() {
		n, err := scanNodeView(rows)
		if err != nil {
			rows.Close()
			return nil, err
		}
		byID[n.ID] = n
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}
	out := make([]RoadmapNode, len(ids))
	for i, id := range ids {
		n, ok := byID[id]
		if !ok {
			return nil, ErrNotFound
		}
		out[i] = n
	}
	return out, attachBelowTx(ctx, tx, actorID, out)
}

// readNodeViewTx is readNodeViewsTx for one node.
func readNodeViewTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID) (*RoadmapNode, error) {
	out, err := readNodeViewsTx(ctx, tx, actorID, []uuid.UUID{nodeID})
	if err != nil {
		return nil, err
	}
	return &out[0], nil
}

// attachBelowTx sets what each node takes from the pages it leads to: Rollup
// and Leaf from the tasks below it, HiddenWaits from those it waits on, Prd
// from the PRD it is linked to, Agreement from the two sides of its date.
func attachBelowTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, nodes []RoadmapNode) error {
	if len(nodes) == 0 {
		return nil
	}
	ids, waiting := make([]uuid.UUID, len(nodes)), []uuid.UUID{}
	for i, n := range nodes {
		ids[i] = n.ID
		if len(n.DependsOn) > 0 {
			waiting = append(waiting, n.ID)
		}
	}
	rows, err := tx.Query(ctx, `SELECT id, parent_id, status, deadline FROM insideout._rollup_nodes($1)`, ids)
	if err != nil {
		return err
	}
	var tree []roadmaptime.TreeNode
	parents := map[string]bool{}
	var n RoadmapNode
	if _, err := pgx.ForEachRow(rows, []any{&n.ID, &n.ParentID, &n.Status, &n.Deadline}, func() error {
		t := treeNode(n.ID, n.ParentID, n.Status, n.Deadline)
		tree, parents[t.ParentID] = append(tree, t), true
		return nil
	}); err != nil {
		return err
	}
	hidden := map[uuid.UUID][]HiddenTask{}
	if len(waiting) > 0 {
		rows, err := tx.Query(ctx, `SELECT node_id, id, owner_name, deadline FROM insideout._waits_on($1) WHERE restricted`, waiting)
		if err != nil {
			return err
		}
		var node uuid.UUID
		var h HiddenTask
		if _, err := pgx.ForEachRow(rows, []any{&node, &h.ID, &h.OwnerName, &h.Deadline}, func() error {
			hidden[node] = append(hidden[node], h)
			return nil
		}); err != nil {
			return err
		}
	}
	r := roadmaptime.Rollups(tree)
	for i := range nodes {
		id := nodes[i].ID
		nodes[i].Rollup, nodes[i].Leaf, nodes[i].HiddenWaits = r[id.String()], !parents[id.String()], hidden[id]
	}
	if err := attachPrdLinksTx(ctx, tx, nodes); err != nil {
		return err
	}
	return attachAgreementsTx(ctx, tx, actorID, nodes)
}
