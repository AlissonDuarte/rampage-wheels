// Package r2 gera URLs pré-assinadas (AWS SigV4) para upload direto de
// telemetria no Cloudflare R2 usando apenas a biblioteca padrão do Go.
package r2

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"
)

const (
	region    = "auto"
	service   = "s3"
	algorithm = "AWS4-HMAC-SHA256"
)

type Presigner struct {
	AccountID       string
	Bucket          string
	AccessKeyID     string
	SecretAccessKey string
	Prefix          string
	Now             func() time.Time
	RandHex         func() (string, error)
}

func NewPresigner(accountID, bucket, accessKeyID, secretAccessKey, prefix string) *Presigner {
	return &Presigner{
		AccountID:       strings.TrimSpace(accountID),
		Bucket:          strings.TrimSpace(bucket),
		AccessKeyID:     strings.TrimSpace(accessKeyID),
		SecretAccessKey: strings.TrimSpace(secretAccessKey),
		Prefix:          strings.TrimSpace(prefix),
		Now:             func() time.Time { return time.Now().UTC() },
		RandHex:         defaultRandHex,
	}
}

func defaultRandHex() (string, error) {
	var b [4]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return hex.EncodeToString(b[:]), nil
}

// SanitizeSegment mantém apenas [a-zA-Z0-9._-], substitui o resto por '_'
// e limita o tamanho. Retorna fallback se vazio ou inválido ("." / "..").
func SanitizeSegment(raw string, maxLen int, fallback string) string {
	var b strings.Builder
	for _, r := range strings.TrimSpace(raw) {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '.' || r == '_' || r == '-' {
			b.WriteRune(r)
		} else {
			b.WriteByte('_')
		}
		if maxLen > 0 && b.Len() >= maxLen {
			break
		}
	}
	s := strings.ReplaceAll(b.String(), "..", "_")
	if s == "" || s == "." {
		return fallback
	}
	return s
}

func sanitizePrefix(raw string) string {
	parts := strings.Split(strings.TrimSpace(raw), "/")
	out := make([]string, 0, len(parts))
	for _, part := range parts {
		trimmed := strings.TrimSpace(part)
		if trimmed == "" || trimmed == "." || trimmed == ".." {
			continue
		}
		out = append(out, SanitizeSegment(trimmed, 32, "perf"))
	}
	if len(out) == 0 {
		return "perf"
	}
	return strings.Join(out, "/")
}

// BuildKey monta o caminho do objeto no bucket:
// <prefix>/<version>/<platform>/<model>/<YYYY-MM-DD>/<YYYYMMDDTHHMMSSZ>_<user_id_curto>_<rand8>.jsonl
func (p *Presigner) BuildKey(now time.Time, version, platform, model, userID, rand8 string) string {
	utc := now.UTC()
	prefix := sanitizePrefix(p.Prefix)
	v := SanitizeSegment(version, 48, "unknown")
	plat := SanitizeSegment(platform, 32, "unknown")
	mod := SanitizeSegment(model, 48, "unknown")
	uid := SanitizeSegment(userID, 12, "anon")
	r8 := SanitizeSegment(rand8, 8, "00000000")
	return fmt.Sprintf("%s/%s/%s/%s/%s/%s_%s_%s.jsonl",
		prefix, v, plat, mod,
		utc.Format("2006-01-02"),
		utc.Format("20060102T150405Z"),
		uid, r8,
	)
}

// PresignPut gera uma URL pré-assinada PUT com SigV4 assinando somente o header host.
func (p *Presigner) PresignPut(key string, ttl time.Duration) (string, error) {
	if p.AccountID == "" || p.Bucket == "" || p.AccessKeyID == "" || p.SecretAccessKey == "" {
		return "", fmt.Errorf("credenciais R2 incompletas")
	}
	nowFn := p.Now
	if nowFn == nil {
		nowFn = func() time.Time { return time.Now().UTC() }
	}
	now := nowFn().UTC()
	ttlSec := int(ttl.Seconds())
	if ttlSec <= 0 {
		ttlSec = 300
	}

	host := fmt.Sprintf("%s.r2.cloudflarestorage.com", p.AccountID)
	canonicalURI := "/" + url.PathEscape(p.Bucket) + "/" + escapePath(strings.TrimLeft(key, "/"))

	amzDate := now.Format("20060102T150405Z")
	dateStamp := now.Format("20060102")
	scope := fmt.Sprintf("%s/%s/%s/aws4_request", dateStamp, region, service)

	query := map[string]string{
		"X-Amz-Algorithm":     algorithm,
		"X-Amz-Credential":    p.AccessKeyID + "/" + scope,
		"X-Amz-Date":          amzDate,
		"X-Amz-Expires":       strconv.Itoa(ttlSec),
		"X-Amz-SignedHeaders": "host",
	}
	canonicalQuery := encodeCanonicalQuery(query)

	canonicalHeaders := "host:" + host + "\n"
	canonicalRequest := strings.Join([]string{
		"PUT",
		canonicalURI,
		canonicalQuery,
		canonicalHeaders,
		"host",
		"UNSIGNED-PAYLOAD",
	}, "\n")

	stringToSign := strings.Join([]string{
		algorithm,
		amzDate,
		scope,
		sha256Hex([]byte(canonicalRequest)),
	}, "\n")

	kDate := hmacSHA256([]byte("AWS4"+p.SecretAccessKey), dateStamp)
	kRegion := hmacSHA256(kDate, region)
	kService := hmacSHA256(kRegion, service)
	kSigning := hmacSHA256(kService, "aws4_request")
	signature := hex.EncodeToString(hmacSHA256(kSigning, stringToSign))

	return fmt.Sprintf("https://%s%s?%s&X-Amz-Signature=%s", host, canonicalURI, canonicalQuery, signature), nil
}

// PresignNewUpload gera uma chave única e retorna a URL pré-assinada.
func (p *Presigner) PresignNewUpload(version, platform, model, userID string, ttl time.Duration) (uploadURL string, key string, err error) {
	nowFn := p.Now
	if nowFn == nil {
		nowFn = func() time.Time { return time.Now().UTC() }
	}
	randFn := p.RandHex
	if randFn == nil {
		randFn = defaultRandHex
	}
	rand8, err := randFn()
	if err != nil {
		return "", "", err
	}
	now := nowFn().UTC()
	key = p.BuildKey(now, version, platform, model, userID, rand8)
	uploadURL, err = p.PresignPut(key, ttl)
	if err != nil {
		return "", "", err
	}
	return uploadURL, key, nil
}

func escapePath(p string) string {
	parts := strings.Split(p, "/")
	for i, part := range parts {
		parts[i] = url.PathEscape(part)
	}
	return strings.Join(parts, "/")
}

func encodeCanonicalQuery(params map[string]string) string {
	keys := make([]string, 0, len(params))
	for k := range params {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, k := range keys {
		parts = append(parts, awsQueryEscape(k)+"="+awsQueryEscape(params[k]))
	}
	return strings.Join(parts, "&")
}

func awsQueryEscape(s string) string {
	return strings.ReplaceAll(url.QueryEscape(s), "+", "%20")
}

func sha256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

func hmacSHA256(key []byte, data string) []byte {
	mac := hmac.New(sha256.New, key)
	mac.Write([]byte(data))
	return mac.Sum(nil)
}
