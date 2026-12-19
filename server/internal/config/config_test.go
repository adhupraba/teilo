package config

import (
	"os"
	"strings"
	"testing"
)

var allEnvNames = []string{
	"TEILO_ADDR",
	"TEILO_DATABASE_URL",
	"TEILO_PUBLIC_URL",
	"TEILO_AUTH_ISSUER",
	"TEILO_AUTH_JWKS_URL",
	"TEILO_AUTH_AUDIENCE",
	"TEILO_SUPABASE_URL",
	"TEILO_SUPABASE_PUBLISHABLE_KEY",
	"TEILO_SUPABASE_SECRET_KEY",
	"TEILO_FCM_CREDENTIALS_FILE",
	"TEILO_WORKER_ENABLED",
	"TEILO_LOG_LEVEL",
	"TEILO_LOG_FORMAT",
	"TEILO_ADMIN_ADDR",
	"TEILO_RATE_LIMIT_DEFAULT",
	"TEILO_RATE_LIMIT_MUTATIONS",
	"TEILO_RATE_LIMIT_INVITE_ACCEPT",
	"TEILO_RATE_LIMIT_CONFIG",
	"TEILO_CHANGE_LOG_RETENTION_DAYS",
	"TEILO_TRUSTED_PROXY_HEADERS",
	"TEILO_OTEL_OTLP_ENDPOINT",
	"TEILO_ANDROID_PACKAGE_NAME",
	"TEILO_ANDROID_SHA256_CERT_FINGERPRINT",
	"TEILO_IOS_BUNDLE_ID",
	"TEILO_IOS_TEAM_ID",
}

func clearTeiloEnv(t *testing.T) {
	t.Helper()
	saved := make(map[string]struct {
		value string
		ok    bool
	})
	for _, name := range allEnvNames {
		value, ok := os.LookupEnv(name)
		saved[name] = struct {
			value string
			ok    bool
		}{value: value, ok: ok}
		if err := os.Unsetenv(name); err != nil {
			t.Fatalf("unset %s: %v", name, err)
		}
	}
	t.Cleanup(func() {
		for name, previous := range saved {
			if previous.ok {
				_ = os.Setenv(name, previous.value)
			} else {
				_ = os.Unsetenv(name)
			}
		}
	})
}

func setRequiredEnv(t *testing.T) {
	t.Helper()
	t.Setenv("TEILO_DATABASE_URL", "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable")
	t.Setenv("TEILO_PUBLIC_URL", "https://teilo.example.com")
	t.Setenv("TEILO_AUTH_ISSUER", "https://auth.example.com/auth/v1")
	t.Setenv("TEILO_AUTH_JWKS_URL", "https://auth.example.com/auth/v1/.well-known/jwks.json")
	t.Setenv("TEILO_SUPABASE_URL", "https://auth.example.com")
	t.Setenv("TEILO_SUPABASE_PUBLISHABLE_KEY", "publishable-key-placeholder")
	t.Setenv("TEILO_SUPABASE_SECRET_KEY", "secret-key-placeholder")
}

func TestLoadDefaultsAndRequired(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}

	if cfg.Addr != ":8080" {
		t.Errorf("Addr = %q, want %q", cfg.Addr, ":8080")
	}
	if cfg.DatabaseURL != "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable" {
		t.Errorf("DatabaseURL = %q", cfg.DatabaseURL)
	}
	if cfg.PublicURL != "https://teilo.example.com" {
		t.Errorf("PublicURL = %q", cfg.PublicURL)
	}
	if cfg.AuthIssuer != "https://auth.example.com/auth/v1" {
		t.Errorf("AuthIssuer = %q", cfg.AuthIssuer)
	}
	if cfg.AuthJWKSURL != "https://auth.example.com/auth/v1/.well-known/jwks.json" {
		t.Errorf("AuthJWKSURL = %q", cfg.AuthJWKSURL)
	}
	if cfg.AuthAudience != "authenticated" {
		t.Errorf("AuthAudience = %q, want %q", cfg.AuthAudience, "authenticated")
	}
	if cfg.SupabaseURL != "https://auth.example.com" {
		t.Errorf("SupabaseURL = %q", cfg.SupabaseURL)
	}
	if cfg.SupabasePublishableKey != "publishable-key-placeholder" {
		t.Errorf("SupabasePublishableKey = %q", cfg.SupabasePublishableKey)
	}
	if cfg.SupabaseSecretKey != "secret-key-placeholder" {
		t.Errorf("SupabaseSecretKey = %q", cfg.SupabaseSecretKey)
	}
	if !cfg.WorkerEnabled {
		t.Errorf("WorkerEnabled = false, want true")
	}
	if cfg.LogLevel != "info" {
		t.Errorf("LogLevel = %q, want %q", cfg.LogLevel, "info")
	}
	if cfg.LogFormat != "json" {
		t.Errorf("LogFormat = %q, want %q", cfg.LogFormat, "json")
	}
	if cfg.RateLimitDefault != 600 {
		t.Errorf("RateLimitDefault = %d, want 600", cfg.RateLimitDefault)
	}
	if cfg.RateLimitMutations != 120 {
		t.Errorf("RateLimitMutations = %d, want 120", cfg.RateLimitMutations)
	}
	if cfg.RateLimitInviteAccept != 20 {
		t.Errorf("RateLimitInviteAccept = %d, want 20", cfg.RateLimitInviteAccept)
	}
	if cfg.RateLimitConfig != 120 {
		t.Errorf("RateLimitConfig = %d, want 120", cfg.RateLimitConfig)
	}
	if cfg.ChangeLogRetentionDays != 90 {
		t.Errorf("ChangeLogRetentionDays = %d, want 90", cfg.ChangeLogRetentionDays)
	}
	if cfg.TrustedProxyHeaders {
		t.Errorf("TrustedProxyHeaders = true, want false")
	}
	if cfg.FCMCredentialsFile != "" {
		t.Errorf("FCMCredentialsFile = %q, want empty", cfg.FCMCredentialsFile)
	}
	if cfg.AdminAddr != "" {
		t.Errorf("AdminAddr = %q, want empty", cfg.AdminAddr)
	}
	if cfg.OTelOTLPEndpoint != "" {
		t.Errorf("OTelOTLPEndpoint = %q, want empty", cfg.OTelOTLPEndpoint)
	}
	if cfg.AndroidPackageName != "" || cfg.AndroidSHA256CertFingerprint != "" ||
		cfg.IOSBundleID != "" || cfg.IOSTeamID != "" {
		t.Errorf("association fields = %q/%q/%q/%q, want empty", cfg.AndroidPackageName, cfg.AndroidSHA256CertFingerprint, cfg.IOSBundleID, cfg.IOSTeamID)
	}
}

func TestLoadRejectsInvalidPublicURL(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)
	t.Setenv("TEILO_PUBLIC_URL", "://not-a-url")

	if _, err := Load(); err == nil {
		t.Fatal("Load() error = nil, want error for invalid TEILO_PUBLIC_URL")
	}
}

func TestLoadRejectsNonPositiveRetention(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)
	t.Setenv("TEILO_CHANGE_LOG_RETENTION_DAYS", "0")

	if _, err := Load(); err == nil {
		t.Fatal("Load() error = nil, want error for non-positive retention")
	}
}

func TestLoadOptionalPushDisabled(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)
	t.Setenv("TEILO_FCM_CREDENTIALS_FILE", "")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v, want nil when push credentials are empty", err)
	}
	if cfg.FCMCredentialsFile != "" {
		t.Errorf("FCMCredentialsFile = %q, want empty", cfg.FCMCredentialsFile)
	}
}

func TestLoadAllowsOptionalFieldsUnsetOrEmpty(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)
	t.Setenv("TEILO_FCM_CREDENTIALS_FILE", "")
	t.Setenv("TEILO_TRUSTED_PROXY_HEADERS", "")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.TrustedProxyHeaders {
		t.Errorf("TrustedProxyHeaders = true, want false")
	}
	if cfg.FCMCredentialsFile != "" {
		t.Errorf("FCMCredentialsFile = %q, want empty", cfg.FCMCredentialsFile)
	}
}

func TestLoadOverridesFromEnv(t *testing.T) {
	clearTeiloEnv(t)
	setRequiredEnv(t)
	t.Setenv("TEILO_ADDR", "127.0.0.1:9090")
	t.Setenv("TEILO_AUTH_AUDIENCE", "teilo")
	t.Setenv("TEILO_FCM_CREDENTIALS_FILE", "/etc/teilo/fcm.json")
	t.Setenv("TEILO_WORKER_ENABLED", "false")
	t.Setenv("TEILO_LOG_LEVEL", "debug")
	t.Setenv("TEILO_LOG_FORMAT", "text")
	t.Setenv("TEILO_ADMIN_ADDR", "127.0.0.1:6060")
	t.Setenv("TEILO_RATE_LIMIT_DEFAULT", "10")
	t.Setenv("TEILO_RATE_LIMIT_MUTATIONS", "11")
	t.Setenv("TEILO_RATE_LIMIT_INVITE_ACCEPT", "12")
	t.Setenv("TEILO_RATE_LIMIT_CONFIG", "13")
	t.Setenv("TEILO_CHANGE_LOG_RETENTION_DAYS", "30")
	t.Setenv("TEILO_TRUSTED_PROXY_HEADERS", "true")
	t.Setenv("TEILO_OTEL_OTLP_ENDPOINT", "http://collector.example.com:4318")
	t.Setenv("TEILO_ANDROID_PACKAGE_NAME", "app.teilo.example")
	t.Setenv("TEILO_ANDROID_SHA256_CERT_FINGERPRINT", "AA:BB:CC")
	t.Setenv("TEILO_IOS_BUNDLE_ID", "app.teilo.example")
	t.Setenv("TEILO_IOS_TEAM_ID", "TEAMID")

	cfg, err := Load()
	if err != nil {
		t.Fatalf("Load() error = %v", err)
	}
	if cfg.Addr != "127.0.0.1:9090" || cfg.AuthAudience != "teilo" {
		t.Errorf("Addr/AuthAudience = %q/%q", cfg.Addr, cfg.AuthAudience)
	}
	if cfg.FCMCredentialsFile != "/etc/teilo/fcm.json" {
		t.Errorf("FCMCredentialsFile = %q", cfg.FCMCredentialsFile)
	}
	if cfg.WorkerEnabled {
		t.Errorf("WorkerEnabled = true, want false")
	}
	if cfg.LogLevel != "debug" || cfg.LogFormat != "text" || cfg.AdminAddr != "127.0.0.1:6060" {
		t.Errorf("logging/admin = %q/%q/%q", cfg.LogLevel, cfg.LogFormat, cfg.AdminAddr)
	}
	if cfg.RateLimitDefault != 10 || cfg.RateLimitMutations != 11 ||
		cfg.RateLimitInviteAccept != 12 || cfg.RateLimitConfig != 13 {
		t.Errorf("rate limits = %d/%d/%d/%d", cfg.RateLimitDefault, cfg.RateLimitMutations, cfg.RateLimitInviteAccept, cfg.RateLimitConfig)
	}
	if cfg.ChangeLogRetentionDays != 30 {
		t.Errorf("ChangeLogRetentionDays = %d, want 30", cfg.ChangeLogRetentionDays)
	}
	if !cfg.TrustedProxyHeaders {
		t.Errorf("TrustedProxyHeaders = false, want true")
	}
	if cfg.OTelOTLPEndpoint != "http://collector.example.com:4318" {
		t.Errorf("OTelOTLPEndpoint = %q", cfg.OTelOTLPEndpoint)
	}
	if cfg.AndroidPackageName != "app.teilo.example" || cfg.AndroidSHA256CertFingerprint != "AA:BB:CC" ||
		cfg.IOSBundleID != "app.teilo.example" || cfg.IOSTeamID != "TEAMID" {
		t.Errorf("association fields = %q/%q/%q/%q", cfg.AndroidPackageName, cfg.AndroidSHA256CertFingerprint, cfg.IOSBundleID, cfg.IOSTeamID)
	}
}

func TestLoadRejectsMissingRequired(t *testing.T) {
	required := []string{
		"TEILO_DATABASE_URL",
		"TEILO_PUBLIC_URL",
		"TEILO_AUTH_ISSUER",
		"TEILO_AUTH_JWKS_URL",
		"TEILO_SUPABASE_URL",
		"TEILO_SUPABASE_PUBLISHABLE_KEY",
		"TEILO_SUPABASE_SECRET_KEY",
	}
	for _, name := range required {
		t.Run(name, func(t *testing.T) {
			clearTeiloEnv(t)
			setRequiredEnv(t)
			t.Setenv(name, "")
			if _, err := Load(); err == nil {
				t.Fatalf("Load() error = nil, want error when %s is missing", name)
			}
		})
	}
}

func TestLoadRejectsInvalidURLsAndLimits(t *testing.T) {
	cases := []struct {
		name  string
		key   string
		value string
	}{
		{name: "supabase url", key: "TEILO_SUPABASE_URL", value: "://bad"},
		{name: "otel endpoint", key: "TEILO_OTEL_OTLP_ENDPOINT", value: "://bad"},
		{name: "negative retention", key: "TEILO_CHANGE_LOG_RETENTION_DAYS", value: "-1"},
		{name: "default rate limit", key: "TEILO_RATE_LIMIT_DEFAULT", value: "0"},
		{name: "mutation rate limit", key: "TEILO_RATE_LIMIT_MUTATIONS", value: "0"},
		{name: "invite rate limit", key: "TEILO_RATE_LIMIT_INVITE_ACCEPT", value: "0"},
		{name: "config rate limit", key: "TEILO_RATE_LIMIT_CONFIG", value: "0"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			clearTeiloEnv(t)
			setRequiredEnv(t)
			t.Setenv(tc.key, tc.value)
			if _, err := Load(); err == nil {
				t.Fatalf("Load() error = nil, want error for %s=%q", tc.key, tc.value)
			}
		})
	}
}

func TestValidateRejectsInvalidConfigWithoutEnv(t *testing.T) {
	valid := Config{
		Addr:                   ":8080",
		DatabaseURL:            "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable",
		PublicURL:              "https://teilo.example.com",
		AuthIssuer:             "https://auth.example.com/auth/v1",
		AuthJWKSURL:            "https://auth.example.com/auth/v1/.well-known/jwks.json",
		AuthAudience:           "authenticated",
		SupabaseURL:            "https://auth.example.com",
		SupabasePublishableKey: "publishable-key-placeholder",
		SupabaseSecretKey:      "secret-key-placeholder",
		RateLimitDefault:       600,
		RateLimitMutations:     120,
		RateLimitInviteAccept:  20,
		RateLimitConfig:        120,
		ChangeLogRetentionDays: 90,
	}
	if err := Validate(valid); err != nil {
		t.Fatalf("Validate(valid) error = %v", err)
	}
	invalid := valid
	invalid.PublicURL = ""
	if err := Validate(invalid); err == nil {
		t.Fatal("Validate(missing public URL) error = nil, want error")
	}
	invalid = valid
	invalid.Addr = ""
	if err := Validate(invalid); err == nil {
		t.Fatal("Validate(missing addr) error = nil, want error")
	}
}

func TestValidateRedactsInvalidURLValues(t *testing.T) {
	const secret = "synthetic-url-secret-value"
	cfg := Config{
		Addr:                   ":8080",
		DatabaseURL:            "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable",
		PublicURL:              "https://teilo.example.com",
		AuthIssuer:             "https://auth.example.com/auth/v1",
		AuthJWKSURL:            "https://auth.example.com/auth/v1/.well-known/jwks.json",
		AuthAudience:           "authenticated",
		SupabaseURL:            "https://auth.example.com",
		SupabasePublishableKey: "publishable-key-placeholder",
		SupabaseSecretKey:      "secret-key-placeholder",
		RateLimitDefault:       600,
		RateLimitMutations:     120,
		RateLimitInviteAccept:  20,
		RateLimitConfig:        120,
		ChangeLogRetentionDays: 90,
	}
	cases := []struct {
		name  string
		apply func(*Config)
	}{
		{name: "public url", apply: func(c *Config) { c.PublicURL = "https://teilo:" + secret + "@[::1" }},
		{name: "supabase url", apply: func(c *Config) { c.SupabaseURL = "https://teilo:" + secret + "@[::1" }},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			invalid := cfg
			tc.apply(&invalid)
			err := Validate(invalid)
			if err == nil {
				t.Fatal("Validate error = nil, want invalid URL error")
			}
			if strings.Contains(err.Error(), secret) {
				t.Fatalf("validation error leaked URL secret: %q", err)
			}
		})
	}
}

func TestLoadForMigrateRequiresOnlyDatabaseURL(t *testing.T) {
	clearTeiloEnv(t)
	t.Setenv("TEILO_DATABASE_URL", "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable")

	cfg, err := LoadForMigrate()
	if err != nil {
		t.Fatalf("LoadForMigrate() error = %v", err)
	}
	if cfg.DatabaseURL != "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo?sslmode=disable" {
		t.Errorf("DatabaseURL = %q", cfg.DatabaseURL)
	}
}

func TestLoadForMigrateRequiresDatabaseURL(t *testing.T) {
	clearTeiloEnv(t)

	if _, err := LoadForMigrate(); err == nil {
		t.Fatal("LoadForMigrate() error = nil, want error when TEILO_DATABASE_URL is missing")
	}
}

func TestConfigValidationErrorEdges(t *testing.T) {
	if err := validateURL("TEILO_PUBLIC_URL", "/relative-only"); err == nil {
		t.Fatal("validateURL(relative) error = nil")
	}
	clearTeiloEnv(t)
	t.Setenv("TEILO_RATE_LIMIT_DEFAULT", "not-an-integer")
	if _, err := Load(); err == nil {
		t.Fatal("Load(invalid env integer) error = nil")
	}
}
