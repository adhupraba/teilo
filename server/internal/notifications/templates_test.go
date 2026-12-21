package notifications

import (
	"encoding/json"
	"reflect"
	"strings"
	"testing"

	"errors"

	"github.com/google/uuid"
)

func mustJSON(t *testing.T, v any) []byte {
	t.Helper()
	data, err := json.Marshal(v)
	if err != nil {
		t.Fatalf("marshal test payload: %v", err)
	}
	return data
}

func assertMessageData(t *testing.T, got, want map[string]string) {
	t.Helper()
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("data = %#v, want %#v", got, want)
	}
}

func TestBuildMessageAllTypes(t *testing.T) {
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e01")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e02")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e03")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e04")
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e05")

	cases := []struct {
		name      string
		typ       string
		payload   map[string]any
		actor     string
		group     string
		locale    string
		wantTitle string
		wantBody  string
		wantData  map[string]string
	}{
		{
			name: "expense_added",
			typ:  "expense_added",
			payload: map[string]any{
				"expense_id": expenseID.String(), "group_id": groupID.String(),
				"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
				"split_mode": "equal", "seq": 17,
			},
			actor: "Alice", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Alice added Dinner · €45.00",
			wantData: map[string]string{
				"type": "expense_added", "group_id": groupID.String(),
				"expense_id": expenseID.String(), "seq": "17",
				"actor_id": userID.String(),
			},
		},
		{
			name: "expense_updated",
			typ:  "expense_updated",
			payload: map[string]any{
				"expense_id": expenseID.String(), "group_id": groupID.String(),
				"description": "Dinner updated", "amount_minor": 5200, "currency": "EUR",
				"split_mode": "equal", "seq": 18,
			},
			actor: "Alice", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Alice updated Dinner updated",
			wantData: map[string]string{
				"type": "expense_updated", "group_id": groupID.String(),
				"expense_id": expenseID.String(), "seq": "18",
				"actor_id": userID.String(),
			},
		},
		{
			name: "expense_deleted",
			typ:  "expense_deleted",
			payload: map[string]any{
				"expense_id": expenseID.String(), "group_id": groupID.String(),
				"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
				"split_mode": "equal", "seq": 19,
			},
			actor: "Alice", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Alice deleted Dinner",
			wantData: map[string]string{
				"type": "expense_deleted", "group_id": groupID.String(),
				"expense_id": expenseID.String(), "seq": "19",
				"actor_id": userID.String(),
			},
		},
		{
			name: "settlement_recorded",
			typ:  "settlement_recorded",
			payload: map[string]any{
				"settlement_id": settlementID.String(), "group_id": groupID.String(),
				"from_user_id": userID.String(), "to_user_id": expenseID.String(),
				"amount_minor": 1000, "currency": "EUR", "seq": 20,
			},
			actor: "Alice", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Alice recorded a payment · €10.00",
			wantData: map[string]string{
				"type": "settlement_recorded", "group_id": groupID.String(),
				"settlement_id": settlementID.String(), "seq": "20",
				"actor_id": userID.String(),
			},
		},
		{
			name: "comment_added",
			typ:  "comment_added",
			payload: map[string]any{
				"comment_id": commentID.String(), "expense_id": expenseID.String(),
				"group_id": groupID.String(), "expense_description": "Dinner", "seq": 21,
			},
			actor: "Alice", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Alice commented on Dinner",
			wantData: map[string]string{
				"type": "comment_added", "group_id": groupID.String(),
				"comment_id": commentID.String(), "expense_id": expenseID.String(), "seq": "21",
				"actor_id": userID.String(),
			},
		},
		{
			name: "member_joined",
			typ:  "member_joined",
			payload: map[string]any{
				"user_id": userID.String(), "group_id": groupID.String(), "seq": 22,
			},
			actor: "Bob", group: "Trip", locale: "en",
			wantTitle: "Trip",
			wantBody:  "Bob joined the group",
			wantData: map[string]string{
				"type": "member_joined", "group_id": groupID.String(), "seq": "22",
				"actor_id": userID.String(),
			},
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			msg, err := BuildMessage(tc.typ, mustJSON(t, tc.payload), userID, tc.actor, tc.group, tc.locale)
			if err != nil {
				t.Fatalf("BuildMessage(%s): %v", tc.typ, err)
			}
			if msg.Title != tc.wantTitle {
				t.Errorf("Title = %q, want %q", msg.Title, tc.wantTitle)
			}
			if msg.Body != tc.wantBody {
				t.Errorf("Body = %q, want %q", msg.Body, tc.wantBody)
			}
			assertMessageData(t, msg.Data, tc.wantData)
		})
	}
}

func TestBuildMessageMoneyFormats(t *testing.T) {
	groupID := uuid.New()
	expenseID := uuid.New()
	actorID := uuid.New()
	cases := []struct {
		name     string
		amount   int64
		currency string
		wantBody string
	}{
		{name: "EUR", amount: 4500, currency: "EUR", wantBody: "Alice added Ramen · €45.00"},
		{name: "USD with grouping", amount: 123456, currency: "USD", wantBody: "Alice added Ramen · $1,234.56"},
		{name: "JPY zero exponent", amount: 500, currency: "JPY", wantBody: "Alice added Ramen · ¥500"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			payload := map[string]any{
				"expense_id": expenseID.String(), "group_id": groupID.String(),
				"description": "Ramen", "amount_minor": tc.amount, "currency": tc.currency,
				"split_mode": "equal", "seq": 3,
			}
			msg, err := BuildMessage("expense_added", mustJSON(t, payload), actorID, "Alice", "Trip", "en")
			if err != nil {
				t.Fatalf("BuildMessage: %v", err)
			}
			if msg.Body != tc.wantBody {
				t.Fatalf("Body = %q, want %q", msg.Body, tc.wantBody)
			}
		})
	}
}

func TestBuildMessageActorFallbackAndLocale(t *testing.T) {
	groupID := uuid.New()
	expenseID := uuid.New()
	actorID := uuid.New()
	payload := mustJSON(t, map[string]any{
		"expense_id": expenseID.String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 9,
	})
	cases := []struct {
		name      string
		actor     string
		group     string
		locale    string
		wantTitle string
		wantBody  string
	}{
		{name: "empty actor falls back to Someone", actor: "", group: "Trip", locale: "en", wantTitle: "Trip", wantBody: "Someone added Dinner · €45.00"},
		{name: "deleted user display name falls back to Someone", actor: "Deleted user", group: "Trip", locale: "en", wantTitle: "Trip", wantBody: "Someone added Dinner · €45.00"},
		{name: "explicit Someone", actor: "Someone", group: "Trip", locale: "en", wantTitle: "Trip", wantBody: "Someone added Dinner · €45.00"},
		{name: "locale en", actor: "Alice", group: "Trip", locale: "en", wantTitle: "Trip", wantBody: "Alice added Dinner · €45.00"},
		{name: "unsupported locale stays English", actor: "Alice", group: "Trip", locale: "fr", wantTitle: "Trip", wantBody: "Alice added Dinner · €45.00"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			msg, err := BuildMessage("expense_added", payload, actorID, tc.actor, tc.group, tc.locale)
			if err != nil {
				t.Fatalf("BuildMessage: %v", err)
			}
			if msg.Title != tc.wantTitle || msg.Body != tc.wantBody {
				t.Fatalf("message = %q/%q, want %q/%q", msg.Title, msg.Body, tc.wantTitle, tc.wantBody)
			}
		})
	}
}

func TestBuildMessageValidationErrorsAreSafe(t *testing.T) {
	groupID := uuid.New()
	expenseID := uuid.New()
	commentID := uuid.New()
	userID := uuid.New()
	actorID := uuid.New()
	secretDescription := "TopSecretDinnerDescription"
	secretAmount := 987654

	cases := []struct {
		name    string
		typ     string
		payload []byte
	}{
		{
			name:    "malformed json",
			typ:     "expense_added",
			payload: []byte(`{"group_id":"` + groupID.String() + `","description":"` + secretDescription + `","amount_minor":987654`),
		},
		{
			name: "unknown type",
			typ:  "group_settings_changed",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "description": secretDescription,
				"amount_minor": secretAmount, "currency": "EUR", "seq": 1,
			}),
		},
		{
			name: "expense missing expense_id",
			typ:  "expense_added",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "description": secretDescription,
				"amount_minor": secretAmount, "currency": "EUR", "seq": 1,
			}),
		},
		{
			name: "settlement missing settlement_id",
			typ:  "settlement_recorded",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "amount_minor": secretAmount, "currency": "EUR", "seq": 1,
			}),
		},
		{
			name: "comment missing comment_id",
			typ:  "comment_added",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "expense_id": expenseID.String(),
				"expense_description": secretDescription, "seq": 1,
			}),
		},
		{
			name: "comment missing expense_id",
			typ:  "comment_added",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "comment_id": commentID.String(),
				"expense_description": secretDescription, "seq": 1,
			}),
		},
		{
			name: "member_joined missing user_id",
			typ:  "member_joined",
			payload: mustJSON(t, map[string]any{
				"group_id": groupID.String(), "seq": 1,
			}),
		},
		{
			name:    "null payload",
			typ:     "member_joined",
			payload: []byte(`null`),
		},
		{
			name:    "missing group_id",
			typ:     "member_joined",
			payload: mustJSON(t, map[string]any{"user_id": userID.String(), "seq": 1}),
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := BuildMessage(tc.typ, tc.payload, actorID, "Alice", "Trip", "en")
			if err == nil {
				t.Fatal("BuildMessage error = nil, want error")
			}
			for _, secret := range []string{secretDescription, "987654", "TopSecret"} {
				if strings.Contains(err.Error(), secret) {
					t.Fatalf("error %q leaked payload data %q", err.Error(), secret)
				}
			}
		})
	}
}

func TestTemplateEdgeCases(t *testing.T) {
	if _, err := parseOutboxPayload(nil); err == nil {
		t.Fatal("parseOutboxPayload(nil) error = nil")
	}
	if _, err := parseOutboxPayload([]byte("{invalid")); err == nil {
		t.Fatal("parseOutboxPayload(invalid) error = nil")
	}
	if _, err := parseOutboxPayload([]byte(`{"seq":1}`)); err == nil {
		t.Fatal("parseOutboxPayload(missing group) error = nil")
	}
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e01")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e02")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e03")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e04")
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e05")

	base := map[string]any{"group_id": groupID.String(), "seq": 1}
	cases := []struct {
		typ     string
		payload map[string]any
	}{
		{"expense_added", base},
		{"expense_updated", base},
		{"expense_deleted", base},
		{"settlement_recorded", base},
		{"comment_added", map[string]any{"group_id": groupID.String(), "expense_id": expenseID.String(), "seq": 1}},
		{"member_joined", base},
		{"unknown_type", base},
	}
	for _, tc := range cases {
		raw, _ := jsonMarshal(tc.payload)
		if _, err := BuildMessage(tc.typ, raw, userID, "Alice", "Trip", "en"); !errors.Is(err, errInvalidPayload) {
			t.Errorf("BuildMessage(%s missing refs) error = %v, want errInvalidPayload", tc.typ, err)
		}
	}
	valid := map[string]any{
		"expense_id": expenseID.String(), "comment_id": commentID.String(),
		"settlement_id": settlementID.String(), "user_id": userID.String(),
		"group_id": groupID.String(), "description": "Dinner",
		"expense_description": "Dinner", "amount_minor": 100, "currency": "EUR", "seq": 2,
	}
	raw, _ := jsonMarshal(valid)
	if msg, err := BuildMessage("member_joined", raw, userID, "Deleted user", "Trip", "en"); err != nil || msg.Body != "Someone joined the group" {
		t.Fatalf("BuildMessage(member_joined deleted actor) = %+v, %v", msg, err)
	}
}

func jsonMarshal(v any) ([]byte, error) {
	return json.Marshal(v)
}

func TestBuildMessageOmitsNilActorID(t *testing.T) {
	groupID := uuid.New()
	expenseID := uuid.New()
	payload := mustJSON(t, map[string]any{
		"expense_id": expenseID.String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 5,
	})
	msg, err := BuildMessage("expense_added", payload, uuid.Nil, "Alice", "Trip", "en")
	if err != nil {
		t.Fatalf("BuildMessage: %v", err)
	}
	if _, ok := msg.Data["actor_id"]; ok {
		t.Fatalf("actor_id present for nil actor: %#v", msg.Data)
	}
}
