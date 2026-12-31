package r2

import (
	"net/url"
	"strings"
	"testing"
	"time"
)

func TestPresignPutDeterministicAndFormat(t *testing.T) {
	fixed := time.Date(2026, 12, 31, 13, 45, 0, 0, time.UTC)
	p := NewPresigner("acct123", "my-bucket", "AKIAEXAMPLE", "secret-key-example", "perf")
	p.Now = func() time.Time { return fixed }
	p.RandHex = func() (string, error) { return "deadbeef", nil }

	u1, key1, err := p.PresignNewUpload("1.2.3", "android", "Pixel 7", "usr_1234567890abcdef", 5*time.Minute)
	if err != nil {
		t.Fatalf("PresignNewUpload erro: %v", err)
	}
	u2, key2, err := p.PresignNewUpload("1.2.3", "android", "Pixel 7", "usr_1234567890abcdef", 5*time.Minute)
	if err != nil {
		t.Fatalf("PresignNewUpload 2 erro: %v", err)
	}
	if u1 != u2 || key1 != key2 {
		t.Fatalf("esperava determinismo com relógio fixo:\n%s\n!=\n%s", u1, u2)
	}

	expectedKey := "perf/1.2.3/android/Pixel_7/2026-12-31/20261231T134500Z_usr_12345678_deadbeef.jsonl"
	if key1 != expectedKey {
		t.Fatalf("chave inesperada:\n got: %s\nwant: %s", key1, expectedKey)
	}

	parsed, err := url.Parse(u1)
	if err != nil {
		t.Fatalf("url inválida: %v", err)
	}
	if parsed.Scheme != "https" || parsed.Host != "acct123.r2.cloudflarestorage.com" {
		t.Fatalf("scheme/host inválidos: %s %s", parsed.Scheme, parsed.Host)
	}
	if parsed.Path != "/my-bucket/"+expectedKey {
		t.Fatalf("path inesperado: %s", parsed.Path)
	}

	q := parsed.Query()
	if q.Get("X-Amz-Algorithm") != "AWS4-HMAC-SHA256" {
		t.Fatalf("algoritmo inesperado: %s", q.Get("X-Amz-Algorithm"))
	}
	if q.Get("X-Amz-Credential") != "AKIAEXAMPLE/20261231/auto/s3/aws4_request" {
		t.Fatalf("credential scope inesperado: %s", q.Get("X-Amz-Credential"))
	}
	if q.Get("X-Amz-Date") != "20261231T134500Z" {
		t.Fatalf("date inesperado: %s", q.Get("X-Amz-Date"))
	}
	if q.Get("X-Amz-Expires") != "300" {
		t.Fatalf("expires inesperado: %s", q.Get("X-Amz-Expires"))
	}
	if q.Get("X-Amz-SignedHeaders") != "host" {
		t.Fatalf("signed headers inesperado: %s", q.Get("X-Amz-SignedHeaders"))
	}
	sig := q.Get("X-Amz-Signature")
	if len(sig) != 64 {
		t.Fatalf("assinatura deveria ter 64 hex chars, veio %d (%q)", len(sig), sig)
	}
}

func TestSanitizeKeyAndTraversal(t *testing.T) {
	p := NewPresigner("acct", "bkt", "ak", "sk", "../../perf/sub")
	fixed := time.Date(2026, 12, 31, 0, 0, 0, 0, time.UTC)
	key := p.BuildKey(fixed, "../v1.0+beta", "iOS / 18", "..", "user@email.com", "abcd1234")
	if strings.Contains(key, "..") {
		t.Fatalf("chave não pode conter '..': %s", key)
	}
	if strings.Contains(key, " ") || strings.Contains(key, "@") || strings.Contains(key, "+") {
		t.Fatalf("chave contém caracteres não sanitizados: %s", key)
	}
	if !strings.HasPrefix(key, "perf/sub/") {
		t.Fatalf("prefixo sanitizado inesperado: %s", key)
	}
	if !strings.HasSuffix(key, ".jsonl") {
		t.Fatalf("chave deveria terminar com .jsonl: %s", key)
	}
}
