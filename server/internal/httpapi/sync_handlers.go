package httpapi

import (
	"context"
	"encoding/json"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func toAPISyncChange(change syncpkg.Change) SyncChange {
	data := change.Data
	if data == nil {
		data = map[string]any{}
	}
	return SyncChange{
		Seq:     change.Seq,
		Type:    SyncChangeType(change.Type),
		Id:      change.ID,
		GroupId: change.GroupID,
		Op:      SyncChangeOp(change.Op),
		Version: change.Version,
		Data:    &data,
	}
}

// PullSync implements GET /v1/sync.
func (s *Server) PullSync(ctx context.Context, request PullSyncRequestObject) (PullSyncResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	cursor := int64(0)
	if request.Params.Cursor != nil {
		if *request.Params.Cursor < 0 {
			return nil, apperr.Validation("The sync query is invalid.",
				apperr.FieldError{Field: "cursor", Message: "must be at least 0"})
		}
		cursor = *request.Params.Cursor
	}
	limit := 0
	if request.Params.Limit != nil {
		if *request.Params.Limit < 1 || *request.Params.Limit > syncpkg.MaxPullLimit {
			return nil, apperr.Validation("The sync query is invalid.",
				apperr.FieldError{Field: "limit", Message: "must be between 1 and 1000"})
		}
		limit = *request.Params.Limit
	}
	pullStart := time.Now()
	result, err := syncpkg.PullSnapshot(ctx, s.pool, userID, cursor, limit)
	if err != nil {
		return nil, err
	}
	if s.telemetry != nil && s.telemetry.Metrics != nil {
		s.telemetry.Metrics.ObserveSyncPull(time.Since(pullStart), len(result.Changes))
	}
	changes := make([]SyncChange, 0, len(result.Changes))
	for _, change := range result.Changes {
		changes = append(changes, toAPISyncChange(change))
	}
	return PullSync200JSONResponse(SyncPullResponse{
		Cursor:  result.Cursor,
		HasMore: result.HasMore,
		Changes: changes,
	}), nil
}

func toAPIProfileFromSync(p syncpkg.Profile) Profile {
	return Profile{
		Id:          p.ID,
		Email:       openapi_types.Email(p.Email),
		DisplayName: p.DisplayName,
		AvatarColor: p.AvatarColor,
		Locale:      p.Locale,
		NotificationPrefs: NotificationPrefs{
			ExpenseAdded:       p.NotificationPrefs.ExpenseAdded,
			ExpenseUpdated:     p.NotificationPrefs.ExpenseUpdated,
			ExpenseDeleted:     p.NotificationPrefs.ExpenseDeleted,
			SettlementRecorded: p.NotificationPrefs.SettlementRecorded,
			CommentAdded:       p.NotificationPrefs.CommentAdded,
			MemberJoined:       p.NotificationPrefs.MemberJoined,
		},
		Version:   p.Version,
		CreatedAt: p.CreatedAt,
		UpdatedAt: p.UpdatedAt,
	}
}

func toAPIPublicProfileFromSync(p syncpkg.PublicProfile) PublicProfile {
	return PublicProfile{
		Id:          p.ID,
		DisplayName: p.DisplayName,
		AvatarColor: p.AvatarColor,
		Locale:      p.Locale,
		Version:     p.Version,
		CreatedAt:   p.CreatedAt,
		UpdatedAt:   p.UpdatedAt,
	}
}

func toAPIGroupMemberFromSync(m syncpkg.GroupMember) GroupMember {
	return GroupMember{
		GroupId:   m.GroupID,
		UserId:    m.UserID,
		Role:      GroupMemberRole(m.Role),
		Muted:     m.Muted,
		JoinedAt:  m.JoinedAt,
		LeftAt:    m.LeftAt,
		Version:   m.Version,
		UpdatedAt: m.UpdatedAt,
	}
}

func toAPIGroupWithMembershipsFromSync(g syncpkg.GroupWithMemberships) GroupWithMemberships {
	memberships := make([]GroupMember, 0, len(g.Memberships))
	for _, m := range g.Memberships {
		memberships = append(memberships, toAPIGroupMemberFromSync(m))
	}
	return GroupWithMemberships{
		Id:            g.ID,
		Name:          g.Name,
		Currency:      g.Currency,
		Icon:          GroupWithMembershipsIcon(g.Icon),
		Color:         g.Color,
		SimplifyDebts: g.SimplifyDebts,
		CreatedBy:     g.CreatedBy,
		Version:       g.Version,
		CreatedAt:     g.CreatedAt,
		UpdatedAt:     g.UpdatedAt,
		Memberships:   memberships,
	}
}

func toAPIExpenseFromSync(e syncpkg.Expense) Expense {
	payers := make([]ExpensePayer, 0, len(e.Payers))
	for _, p := range e.Payers {
		payers = append(payers, ExpensePayer{
			UserId:      p.UserID,
			AmountMinor: p.AmountMinor,
		})
	}
	splits := make([]ExpenseSplit, 0, len(e.Splits))
	for _, s := range e.Splits {
		var inputValue *int64
		if s.InputValue != nil {
			v := *s.InputValue
			inputValue = &v
		}
		splits = append(splits, ExpenseSplit{
			UserId:      s.UserID,
			AmountMinor: s.AmountMinor,
			InputValue:  inputValue,
		})
	}
	var expenseDate openapi_types.Date
	if parsed, err := time.Parse("2006-01-02", e.ExpenseDate); err == nil {
		expenseDate = openapi_types.Date{Time: parsed}
	}
	return Expense{
		Id:          e.ID,
		GroupId:     e.GroupID,
		Description: e.Description,
		AmountMinor: e.AmountMinor,
		Currency:    e.Currency,
		Category:    ExpenseCategory(e.Category),
		ExpenseDate: expenseDate,
		Notes:       e.Notes,
		SplitMode:   ExpenseSplitMode(e.SplitMode),
		CreatedBy:   e.CreatedBy,
		Version:     e.Version,
		CreatedAt:   e.CreatedAt,
		UpdatedAt:   e.UpdatedAt,
		Payers:      payers,
		Splits:      splits,
	}
}

func toAPISettlementFromSync(s syncpkg.Settlement) Settlement {
	var settlementDate openapi_types.Date
	if parsed, err := time.Parse("2006-01-02", s.SettlementDate); err == nil {
		settlementDate = openapi_types.Date{Time: parsed}
	}
	return Settlement{
		Id:             s.ID,
		GroupId:        s.GroupID,
		FromUserId:     s.FromUserID,
		ToUserId:       s.ToUserID,
		AmountMinor:    s.AmountMinor,
		Currency:       s.Currency,
		SettlementDate: settlementDate,
		Note:           s.Note,
		CreatedBy:      s.CreatedBy,
		Version:        s.Version,
		CreatedAt:      s.CreatedAt,
		UpdatedAt:      s.UpdatedAt,
	}
}

func toAPICommentFromSync(c syncpkg.Comment) Comment {
	return Comment{
		Id:        c.ID,
		GroupId:   c.GroupID,
		ExpenseId: c.ExpenseID,
		AuthorId:  c.AuthorID,
		Body:      c.Body,
		Version:   c.Version,
		CreatedAt: c.CreatedAt,
		UpdatedAt: c.UpdatedAt,
	}
}

func toAPIActivityFromSync(a syncpkg.Activity) (Activity, error) {
	payload := map[string]any{}
	if len(a.Payload) > 0 && string(a.Payload) != "null" {
		if err := json.Unmarshal(a.Payload, &payload); err != nil {
			return Activity{}, apperr.Internal()
		}
		if payload == nil {
			payload = map[string]any{}
		}
	}
	return Activity{
		Id:           a.ID,
		GroupId:      a.GroupID,
		Type:         ActivityType(a.Type),
		ActorId:      a.ActorID,
		ExpenseId:    a.ExpenseID,
		SettlementId: a.SettlementID,
		CommentId:    a.CommentID,
		Payload:      payload,
		CreatedAt:    a.CreatedAt,
	}, nil
}

func toAPIBootstrapResponseFromSync(res syncpkg.BootstrapResponse) (BootstrapResponse, error) {
	groups := make([]GroupWithMemberships, 0, len(res.Groups))
	for _, g := range res.Groups {
		groups = append(groups, toAPIGroupWithMembershipsFromSync(g))
	}
	profiles := make([]PublicProfile, 0, len(res.Profiles))
	for _, p := range res.Profiles {
		profiles = append(profiles, toAPIPublicProfileFromSync(p))
	}
	expenses := make([]Expense, 0, len(res.Expenses))
	for _, e := range res.Expenses {
		expenses = append(expenses, toAPIExpenseFromSync(e))
	}
	settlements := make([]Settlement, 0, len(res.Settlements))
	for _, s := range res.Settlements {
		settlements = append(settlements, toAPISettlementFromSync(s))
	}
	comments := make([]Comment, 0, len(res.Comments))
	for _, c := range res.Comments {
		comments = append(comments, toAPICommentFromSync(c))
	}
	activity := make([]Activity, 0, len(res.Activity))
	for _, a := range res.Activity {
		item, err := toAPIActivityFromSync(a)
		if err != nil {
			return BootstrapResponse{}, err
		}
		activity = append(activity, item)
	}
	return BootstrapResponse{
		Cursor:      res.Cursor,
		Me:          toAPIProfileFromSync(res.Me),
		Groups:      groups,
		Profiles:    profiles,
		Expenses:    expenses,
		Settlements: settlements,
		Comments:    comments,
		Activity:    activity,
	}, nil
}

func toAPISnapshotResponseFromSync(res syncpkg.SnapshotResponse) (SnapshotResponse, error) {
	profiles := make([]PublicProfile, 0, len(res.Profiles))
	for _, p := range res.Profiles {
		profiles = append(profiles, toAPIPublicProfileFromSync(p))
	}
	expenses := make([]Expense, 0, len(res.Expenses))
	for _, e := range res.Expenses {
		expenses = append(expenses, toAPIExpenseFromSync(e))
	}
	settlements := make([]Settlement, 0, len(res.Settlements))
	for _, s := range res.Settlements {
		settlements = append(settlements, toAPISettlementFromSync(s))
	}
	comments := make([]Comment, 0, len(res.Comments))
	for _, c := range res.Comments {
		comments = append(comments, toAPICommentFromSync(c))
	}
	activity := make([]Activity, 0, len(res.Activity))
	for _, a := range res.Activity {
		item, err := toAPIActivityFromSync(a)
		if err != nil {
			return SnapshotResponse{}, err
		}
		activity = append(activity, item)
	}
	return SnapshotResponse{
		Cursor:      res.Cursor,
		Group:       toAPIGroupWithMembershipsFromSync(res.Group),
		Profiles:    profiles,
		Expenses:    expenses,
		Settlements: settlements,
		Comments:    comments,
		Activity:    activity,
	}, nil
}

// BootstrapSync implements GET /v1/sync/bootstrap.
func (s *Server) BootstrapSync(ctx context.Context, request BootstrapSyncRequestObject) (BootstrapSyncResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	result, err := syncpkg.Bootstrap(ctx, s.pool, userID)
	if err != nil {
		return nil, err
	}
	response, err := toAPIBootstrapResponseFromSync(result)
	if err != nil {
		return nil, err
	}
	return BootstrapSync200JSONResponse(response), nil
}

// WatchSync implements GET /v1/sync/watch.
func (s *Server) WatchSync(ctx context.Context, request WatchSyncRequestObject) (WatchSyncResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	w, r, ok := responseContextFromContext(ctx)
	if !ok {
		return nil, apperr.Internal()
	}
	if s.deps.Hub == nil {
		return nil, apperr.Internal()
	}
	// Long-lived SSE streams block until disconnect, so the post-handler wake
	// hook cannot re-arm lazy listeners while the stream is open. Re-arm first.
	if s.deps.Hooks.OnWatchOpen != nil {
		s.deps.Hooks.OnWatchOpen(ctx)
	}
	s.deps.Hub.ServeHTTP(w, r.WithContext(ctx), userID)
	return nil, nil
}

// GetGroupSnapshot implements GET /v1/groups/{id}/snapshot.
func (s *Server) GetGroupSnapshot(ctx context.Context, request GetGroupSnapshotRequestObject) (GetGroupSnapshotResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	groupID := uuid.UUID(request.Id)
	result, err := syncpkg.Snapshot(ctx, s.pool, userID, groupID)
	if err != nil {
		return nil, err
	}
	response, err := toAPISnapshotResponseFromSync(result)
	if err != nil {
		return nil, err
	}
	return GetGroupSnapshot200JSONResponse(response), nil
}
