package httpapi

import (
	"net/http"
	"strings"
	"sync/atomic"
	"time"

	"github.com/clashofcars/backend/internal/ratelimit"
)

var telemetryCalls atomic.Int64

var allowedTelemetryContentTypes = map[string]bool{
	"application/x-ndjson": true,
	"application/gzip":     true,
	"text/plain":           true,
}

func (s *Server) handleTelemetryUploadURL(w http.ResponseWriter, r *http.Request) {
	if telemetryCalls.Add(1)%500 == 0 {
		s.telemetryByUser.Cleanup(10 * time.Minute)
		s.telemetryByIP.Cleanup(10 * time.Minute)
	}
	if !s.telemetryByIP.Allow(ratelimit.ClientIP(r)) || !s.telemetryByUser.Allow(userID(r)) {
		w.Header().Set("Retry-After", "15")
		writeError(w, http.StatusTooManyRequests, "muitas requisições de telemetria; aguarde antes de tentar novamente")
		return
	}
	if s.r2 == nil || !s.cfg.R2Enabled() {
		writeError(w, http.StatusServiceUnavailable, "telemetry_disabled")
		return
	}

	var req struct {
		Bytes       int    `json:"bytes"`
		ContentType string `json:"content_type"`
		Version     string `json:"version"`
		Platform    string `json:"platform"`
		Model       string `json:"model"`
		MatchID     string `json:"match_id"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	maxBytes := s.cfg.R2MaxUploadBytes
	if req.Bytes <= 0 || req.Bytes > maxBytes {
		writeError(w, http.StatusBadRequest, "bytes deve ser maior que 0 e menor ou igual ao limite permitido")
		return
	}

	ct := strings.TrimSpace(req.ContentType)
	if ct == "" {
		ct = "application/x-ndjson"
	}
	if !allowedTelemetryContentTypes[ct] {
		writeError(w, http.StatusBadRequest, "content_type inválido; use application/x-ndjson, application/gzip ou text/plain")
		return
	}

	ttlSec := s.cfg.R2PresignTTLSeconds
	uploadURL, key, err := s.r2.PresignNewUpload(req.Version, req.Platform, req.Model, userID(r), time.Duration(ttlSec)*time.Second)
	if err != nil {
		s.log.Error("falha ao gerar url de telemetria", "err", err)
		writeError(w, http.StatusInternalServerError, "erro ao gerar url de upload")
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"upload_url":         uploadURL,
		"key":                key,
		"method":             "PUT",
		"headers":            map[string]string{"Content-Type": ct},
		"expires_in_seconds": ttlSec,
		"max_bytes":          maxBytes,
	})
}
