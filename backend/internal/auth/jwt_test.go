package auth

import (
	"testing"
	"time"
)

func TestAccessTokensAreUnique(t *testing.T) {
	m := NewTokenManager("segredo", time.Minute, time.Hour)
	a, err := m.IssueAccessToken("u", "password", "d")
	if err != nil {
		t.Fatal(err)
	}
	b, _ := m.IssueAccessToken("u", "password", "d")
	if a == b {
		t.Fatal("tokens iguais no mesmo segundo")
	}
}
