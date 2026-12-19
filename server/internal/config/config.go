// Package config loads and validates the Teilo server configuration from
// TEILO_* environment variables.
package config

import (
	"fmt"
	"net/url"
	"strings"

	"github.com/caarlos0/env/v11"
)

// Config holds the runtime configuration for the Teilo server binary.
type Config struct {
	Addr                         string `env:"TEILO_ADDR" envDefault:":8080"`
	DatabaseURL                  string `env:"TEILO_DATABASE_URL"`
	PublicURL                    string `env:"TEILO_PUBLIC_URL"`
	AuthIssuer                   string `env:"TEILO_AUTH_ISSUER"`
	AuthJWKSURL                  string `env:"TEILO_AUTH_JWKS_URL"`
	AuthAudience                 string `env:"TEILO_AUTH_AUDIENCE" envDefault:"authenticated"`
	SupabaseURL                  string `env:"TEILO_SUPABASE_URL"`
	SupabasePublishableKey       string `env:"TEILO_SUPABASE_PUBLISHABLE_KEY"`
	SupabaseSecretKey            string `env:"TEILO_SUPABASE_SECRET_KEY"`
	FCMCredentialsFile           string `env:"TEILO_FCM_CREDENTIALS_FILE"`
	WorkerEnabled                bool   `env:"TEILO_WORKER_ENABLED" envDefault:"true"`
	LogLevel                     string `env:"TEILO_LOG_LEVEL" envDefault:"info"`
	LogFormat                    string `env:"TEILO_LOG_FORMAT" envDefault:"json"`
	AdminAddr                    string `env:"TEILO_ADMIN_ADDR"`
	RateLimitDefault             int    `env:"TEILO_RATE_LIMIT_DEFAULT" envDefault:"600"`
	RateLimitMutations           int    `env:"TEILO_RATE_LIMIT_MUTATIONS" envDefault:"120"`
	RateLimitInviteAccept        int    `env:"TEILO_RATE_LIMIT_INVITE_ACCEPT" envDefault:"20"`
	RateLimitConfig              int    `env:"TEILO_RATE_LIMIT_CONFIG" envDefault:"120"`
	ChangeLogRetentionDays       int    `env:"TEILO_CHANGE_LOG_RETENTION_DAYS" envDefault:"90"`
	TrustedProxyHeaders          bool   `env:"TEILO_TRUSTED_PROXY_HEADERS"`
	OTelOTLPEndpoint             string `env:"TEILO_OTEL_OTLP_ENDPOINT"`
	AndroidPackageName           string `env:"TEILO_ANDROID_PACKAGE_NAME"`
	AndroidSHA256CertFingerprint string `env:"TEILO_ANDROID_SHA256_CERT_FINGERPRINT"`
	IOSBundleID                  string `env:"TEILO_IOS_BUNDLE_ID"`
	IOSTeamID                    string `env:"TEILO_IOS_TEAM_ID"`
}

// Load reads and validates the full configuration required by `teilo serve`.
func Load() (Config, error) {
	var cfg Config
	if err := env.Parse(&cfg); err != nil {
		return Config{}, fmt.Errorf("load config: %w", err)
	}
	if err := Validate(cfg); err != nil {
		return Config{}, err
	}
	return cfg, nil
}

// Validate checks a loaded Config for the fields required by `teilo serve`.
// It never includes configuration values in returned errors.
func Validate(cfg Config) error {
	if strings.TrimSpace(cfg.Addr) == "" {
		return fmt.Errorf("TEILO_ADDR is required")
	}
	return validateServe(&cfg)
}

// LoadForMigrate reads the minimal configuration required by `teilo migrate`.
func LoadForMigrate() (Config, error) {
	var minimal struct {
		DatabaseURL string `env:"TEILO_DATABASE_URL"`
	}
	if err := env.Parse(&minimal); err != nil {
		return Config{}, fmt.Errorf("load migrate config: %w", err)
	}
	if strings.TrimSpace(minimal.DatabaseURL) == "" {
		return Config{}, fmt.Errorf("TEILO_DATABASE_URL is required")
	}
	return Config{DatabaseURL: minimal.DatabaseURL}, nil
}

func validateServe(cfg *Config) error {
	required := []struct {
		name  string
		value string
	}{
		{name: "TEILO_DATABASE_URL", value: cfg.DatabaseURL},
		{name: "TEILO_PUBLIC_URL", value: cfg.PublicURL},
		{name: "TEILO_AUTH_ISSUER", value: cfg.AuthIssuer},
		{name: "TEILO_AUTH_JWKS_URL", value: cfg.AuthJWKSURL},
		{name: "TEILO_SUPABASE_URL", value: cfg.SupabaseURL},
		{name: "TEILO_SUPABASE_PUBLISHABLE_KEY", value: cfg.SupabasePublishableKey},
		{name: "TEILO_SUPABASE_SECRET_KEY", value: cfg.SupabaseSecretKey},
	}
	for _, field := range required {
		if strings.TrimSpace(field.value) == "" {
			return fmt.Errorf("%s is required", field.name)
		}
	}

	urls := []struct {
		name  string
		value string
	}{
		{name: "TEILO_PUBLIC_URL", value: cfg.PublicURL},
		{name: "TEILO_SUPABASE_URL", value: cfg.SupabaseURL},
		{name: "TEILO_OTEL_OTLP_ENDPOINT", value: cfg.OTelOTLPEndpoint},
	}
	for _, field := range urls {
		if field.value == "" {
			continue
		}
		if err := validateURL(field.name, field.value); err != nil {
			return err
		}
	}

	if cfg.ChangeLogRetentionDays <= 0 {
		return fmt.Errorf("TEILO_CHANGE_LOG_RETENTION_DAYS must be greater than 0")
	}
	limits := []struct {
		name  string
		value int
	}{
		{name: "TEILO_RATE_LIMIT_DEFAULT", value: cfg.RateLimitDefault},
		{name: "TEILO_RATE_LIMIT_MUTATIONS", value: cfg.RateLimitMutations},
		{name: "TEILO_RATE_LIMIT_INVITE_ACCEPT", value: cfg.RateLimitInviteAccept},
		{name: "TEILO_RATE_LIMIT_CONFIG", value: cfg.RateLimitConfig},
	}
	for _, field := range limits {
		if field.value <= 0 {
			return fmt.Errorf("%s must be greater than 0", field.name)
		}
	}
	return nil
}

func validateURL(name, value string) error {
	parsed, err := url.Parse(value)
	if err != nil {
		// url.Parse errors include the raw input, which may carry userinfo or
		// tokens; never echo the value in validation errors.
		return fmt.Errorf("%s is not a valid URL", name)
	}
	if parsed.Scheme == "" || parsed.Host == "" {
		return fmt.Errorf("%s is not a valid URL: scheme and host are required", name)
	}
	return nil
}
