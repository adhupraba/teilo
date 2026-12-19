package httpapi

import (
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
)

func TestPublicAssociationFilesConfiguredAndUnconfigured(t *testing.T) {
	t.Run("unconfigured returns generic 404 problems", func(t *testing.T) {
		api := newTestAPI(t, testConfig(), nil, Hooks{})
		handler := api.srv.Handler()
		for _, target := range []string{"/.well-known/apple-app-site-association", "/.well-known/assetlinks.json"} {
			rec := doRequest(t, handler, http.MethodGet, target, "", nil)
			assertProblem(t, rec, http.StatusNotFound, "not_found")
			assertNoSecrets(t, "unconfigured association problem", rec.Body.String(), "TEAM", "app.teilo.example", "android_app", "sha256", testBearer)
		}
	})

	t.Run("partial configuration is still 404 and leaks nothing", func(t *testing.T) {
		cases := []struct {
			name   string
			mutate func(*config.Config)
			target string
			secret string
		}{
			{"apple team only", func(c *config.Config) { c.IOSTeamID = "PARTIALTEAM" }, "/.well-known/apple-app-site-association", "PARTIALTEAM"},
			{"apple bundle only", func(c *config.Config) { c.IOSBundleID = "partial.bundle" }, "/.well-known/apple-app-site-association", "partial.bundle"},
			{"android package only", func(c *config.Config) { c.AndroidPackageName = "partial.package" }, "/.well-known/assetlinks.json", "partial.package"},
			{"android fingerprint only", func(c *config.Config) { c.AndroidSHA256CertFingerprint = strings.Repeat("CD", 32) }, "/.well-known/assetlinks.json", strings.Repeat("CD", 32)},
		}
		for _, tc := range cases {
			t.Run(tc.name, func(t *testing.T) {
				cfg := testConfig()
				tc.mutate(&cfg)
				api := newTestAPI(t, cfg, nil, Hooks{})
				rec := doRequest(t, api.srv.Handler(), http.MethodGet, tc.target, "", nil)
				assertProblem(t, rec, http.StatusNotFound, "not_found")
				assertNoSecrets(t, "partial association problem", rec.Body.String(), tc.secret)
			})
		}
	})

	t.Run("configured returns exact association documents", func(t *testing.T) {
		cfg := testConfig()
		cfg.IOSTeamID = "TEAM123456"
		cfg.IOSBundleID = "app.teilo.example"
		cfg.AndroidPackageName = "app.teilo.example"
		cfg.AndroidSHA256CertFingerprint = strings.Repeat("AB", 32)
		api := newTestAPI(t, cfg, nil, Hooks{})
		handler := api.srv.Handler()

		rec := doRequest(t, handler, http.MethodGet, "/.well-known/apple-app-site-association", "", nil)
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
			t.Fatalf("apple association = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
		}
		var apple map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &apple); err != nil {
			t.Fatalf("decode apple association: %v; body=%s", err, rec.Body.String())
		}
		if len(apple) != 1 {
			t.Fatalf("apple association top-level keys = %v, want applinks only", apple)
		}
		applinks, ok := apple["applinks"].(map[string]any)
		if !ok || len(applinks) != 1 {
			t.Fatalf("applinks = %#v", apple["applinks"])
		}
		details, ok := applinks["details"].([]any)
		if !ok || len(details) != 1 {
			t.Fatalf("applinks details = %#v", applinks["details"])
		}
		detail := details[0].(map[string]any)
		if len(detail) != 2 {
			t.Fatalf("applinks detail keys = %#v, want appIDs and components", detail)
		}
		appIDs := detail["appIDs"].([]any)
		if len(appIDs) != 1 || appIDs[0] != "TEAM123456.app.teilo.example" {
			t.Fatalf("appIDs = %#v", appIDs)
		}
		components := detail["components"].([]any)
		if len(components) != 2 {
			t.Fatalf("components = %#v, want two paths", components)
		}
		first := components[0].(map[string]any)
		second := components[1].(map[string]any)
		if first["/"] != "/invite/*" || second["/"] != "/join/*" {
			t.Fatalf("components = %#v, want /invite/* then /join/*", components)
		}

		rec = doRequest(t, handler, http.MethodGet, "/.well-known/assetlinks.json", "", nil)
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
			t.Fatalf("assetlinks = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
		}
		var links []map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &links); err != nil || len(links) != 1 {
			t.Fatalf("decode assetlinks: %v; body=%s", err, rec.Body.String())
		}
		link := links[0]
		if len(link) != 2 {
			t.Fatalf("assetlinks entry keys = %#v, want relation and target", link)
		}
		relation := link["relation"].([]any)
		if len(relation) != 1 || relation[0] != "delegate_permission/common.handle_all_urls" {
			t.Fatalf("assetlinks relation = %#v", relation)
		}
		target := link["target"].(map[string]any)
		if len(target) != 3 {
			t.Fatalf("assetlinks target keys = %#v, want namespace/package_name/sha256_cert_fingerprints", target)
		}
		if target["namespace"] != "android_app" || target["package_name"] != "app.teilo.example" {
			t.Fatalf("assetlinks target = %#v", target)
		}
		fingerprints := target["sha256_cert_fingerprints"].([]any)
		if len(fingerprints) != 1 || fingerprints[0] != strings.Repeat("AB", 32) {
			t.Fatalf("assetlinks fingerprints = %#v", fingerprints)
		}

		// Public association endpoints ignore an invalid bearer token.
		for _, target := range []string{"/.well-known/apple-app-site-association", "/.well-known/assetlinks.json"} {
			rec := doRequest(t, handler, http.MethodGet, target, "", map[string]string{"Authorization": "Bearer bogus"})
			if rec.Code != http.StatusOK {
				t.Fatalf("%s with bogus bearer = %d, want 200", target, rec.Code)
			}
		}
	})
}

func TestJoinFallbackIsGenericAndNeverReflectsInviteData(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	api.enableSpanCapture(t)
	handler := api.srv.Handler()

	inviter := idgen.NewUUIDv7()
	member := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, inviter, "inviter@example.com", "Inviter Secretname")
	insertHTTPProfile(t, pool, member, "member@example.com", "Member Secretname")
	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, inviter, "Join Fallback Secret Group", false)
	insertHTTPMembership(t, pool, groupID, inviter, "owner", false)
	insertHTTPMembership(t, pool, groupID, member, "member", false)
	token := inviteTokenFixture('J')
	insertHTTPInvite(t, pool, idgen.NewUUIDv7(), groupID, inviter, token, time.Now().UTC().Add(time.Hour), 5, 0, false)

	target := "/join/" + token + "?email=inviter@example.com&description=Secret%20Dinner&amount=4500"
	rec := doRequest(t, handler, http.MethodGet, target, "", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("join fallback status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "text/html; charset=utf-8" {
		t.Fatalf("join fallback Content-Type = %q, want text/html; charset=utf-8", ct)
	}
	body := rec.Body.String()
	for _, want := range []string{"<title>Teilo</title>", "Open this invite in the Teilo app.", `href="teilo://"`} {
		if !strings.Contains(body, want) {
			t.Errorf("join fallback body missing %q: %s", want, body)
		}
	}
	secrets := []string{
		token, "Join Fallback Secret Group", "Inviter Secretname", "Member Secretname",
		"inviter@example.com", "member@example.com", "Secret Dinner", "4500", testBearer,
	}
	assertNoSecrets(t, "join fallback body", body, secrets...)

	// Unknown tokens return the same static page (always 200, no token reflection).
	unknownToken := inviteTokenFixture('Z')
	unknownRec := doRequest(t, handler, http.MethodGet, "/join/"+unknownToken, "", map[string]string{"Authorization": "Bearer bogus"})
	if unknownRec.Code != http.StatusOK {
		t.Fatalf("unknown join fallback status = %d, want 200; body=%s", unknownRec.Code, unknownRec.Body.String())
	}
	if unknownRec.Body.String() != body {
		t.Fatalf("join fallback body differs for unknown token:\n%s\nvs\n%s", unknownRec.Body.String(), body)
	}
	assertNoSecrets(t, "unknown join fallback body", unknownRec.Body.String(), unknownToken)

	assertNoSecrets(t, "join fallback logs", api.logs.String(), secrets...)
	assertNoSecrets(t, "join fallback logs unknown", api.logs.String(), unknownToken)
	if !strings.Contains(api.logs.String(), `"route":"/join/{token}"`) {
		t.Fatalf("join fallback logs missing safe route template: %s", api.logs.String())
	}
}
