package httpapi

import (
	"bytes"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/config"
	"github.com/clashofcars/backend/internal/domain"
)

func newTestTelemetryServer(t *testing.T, withR2 bool) (*Server, *auth.TokenManager) {
	t.Helper()
	tm := auth.NewTokenManager("test-secret-key", 15*time.Minute, 24*time.Hour)
	a := auth.NewService(nil, tm, nil)
	cfg := config.Config{
		CORSAllowedOrigins:  []string{"*"},
		RateLimitRPS:        100,
		RateLimitBurst:      100,
		R2Prefix:            "perf",
		R2MaxUploadBytes:    2097152,
		R2PresignTTLSeconds: 300,
	}
	if withR2 {
		cfg.R2AccountID = "acct123"
		cfg.R2Bucket = "rampage-telemetry"
		cfg.R2AccessKeyID = "AKIAEXAMPLE"
		cfg.R2SecretAccessKey = "secret-example"
	}
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := NewServer(nil, a, nil, NewHub(a, nil, log), cfg, log)
	return srv, tm
}

func doTelemetryReq(t *testing.T, h http.Handler, token, body, ip string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/v1/telemetry/upload-url", bytes.NewBufferString(body))
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	if ip != "" {
		req.RemoteAddr = ip + ":12345"
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestTelemetryUploadURL(t *testing.T) {
	t.Run("401 sem token", func(t *testing.T) {
		srv, _ := newTestTelemetryServer(t, true)
		rec := doTelemetryReq(t, srv.Router(), "", `{"bytes":100}`, "10.0.0.1")
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("esperava 401, veio %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("503 sem R2", func(t *testing.T) {
		srv, tm := newTestTelemetryServer(t, false)
		tok, err := tm.IssueAccessToken("user-1", string(domain.ProviderGuest), "dev-1")
		if err != nil {
			t.Fatal(err)
		}
		rec := doTelemetryReq(t, srv.Router(), tok, `{"bytes":100}`, "10.0.0.2")
		if rec.Code != http.StatusServiceUnavailable {
			t.Fatalf("esperava 503, veio %d (%s)", rec.Code, rec.Body.String())
		}
		var out map[string]string
		if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil || out["error"] != "telemetry_disabled" {
			t.Fatalf("esperava error=telemetry_disabled, veio %s", rec.Body.String())
		}
	})

	t.Run("400 bytes ou content_type inválido", func(t *testing.T) {
		srv, tm := newTestTelemetryServer(t, true)
		tok, err := tm.IssueAccessToken("user-2", string(domain.ProviderPassword), "dev-2")
		if err != nil {
			t.Fatal(err)
		}
		cases := []string{
			`{"bytes":0}`,
			`{"bytes":-5}`,
			`{"bytes":2097153}`,
			`{"bytes":1024,"content_type":"application/octet-stream"}`,
		}
		for i, body := range cases {
			rec := doTelemetryReq(t, srv.Router(), tok, body, "10.0.0.3")
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("caso %d (%s): esperava 400, veio %d (%s)", i, body, rec.Code, rec.Body.String())
			}
		}
	})

	t.Run("200 com URL pré-assinada válida (inclusive guest)", func(t *testing.T) {
		srv, tm := newTestTelemetryServer(t, true)
		tok, err := tm.IssueAccessToken("guest-abc123", string(domain.ProviderGuest), "dev-3")
		if err != nil {
			t.Fatal(err)
		}
		rec := doTelemetryReq(t, srv.Router(), tok, `{"bytes":4096,"version":"1.0.0","platform":"android","model":"SM-A546E","match_id":"local-1"}`, "10.0.0.4")
		if rec.Code != http.StatusOK {
			t.Fatalf("esperava 200, veio %d (%s)", rec.Code, rec.Body.String())
		}
		var out struct {
			UploadURL        string            `json:"upload_url"`
			Key              string            `json:"key"`
			Method           string            `json:"method"`
			Headers          map[string]string `json:"headers"`
			ExpiresInSeconds int               `json:"expires_in_seconds"`
			MaxBytes         int               `json:"max_bytes"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
			t.Fatalf("json inválido: %v", err)
		}
		if out.Method != "PUT" || out.Headers["Content-Type"] != "application/x-ndjson" {
			t.Fatalf("method/headers inesperados: %+v", out)
		}
		if out.ExpiresInSeconds != 300 || out.MaxBytes != 2097152 {
			t.Fatalf("ttl/max_bytes inesperados: %d / %d", out.ExpiresInSeconds, out.MaxBytes)
		}
		if !strings.HasPrefix(out.UploadURL, "https://acct123.r2.cloudflarestorage.com/rampage-telemetry/") {
			t.Fatalf("upload_url inesperada: %s", out.UploadURL)
		}
		if !strings.Contains(out.UploadURL, "X-Amz-SignedHeaders=host") || !strings.Contains(out.UploadURL, "X-Amz-Signature=") {
			t.Fatalf("assinatura ausente na upload_url: %s", out.UploadURL)
		}
	})

	t.Run("429 no rate limit por usuário", func(t *testing.T) {
		srv, tm := newTestTelemetryServer(t, true)
		tok, err := tm.IssueAccessToken("user-rl", string(domain.ProviderPassword), "dev-4")
		if err != nil {
			t.Fatal(err)
		}
		h := srv.Router()
		for i := 0; i < 4; i++ {
			rec := doTelemetryReq(t, h, tok, `{"bytes":512}`, "10.0.0.5")
			if rec.Code != http.StatusOK {
				t.Fatalf("req %d deveria passar (burst 4), veio %d (%s)", i, rec.Code, rec.Body.String())
			}
		}
		rec := doTelemetryReq(t, h, tok, `{"bytes":512}`, "10.0.0.5")
		if rec.Code != http.StatusTooManyRequests {
			t.Fatalf("5a req deveria dar 429, veio %d (%s)", rec.Code, rec.Body.String())
		}
	})
}
