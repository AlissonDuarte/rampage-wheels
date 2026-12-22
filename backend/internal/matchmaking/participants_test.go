package matchmaking

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"testing"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

type profileStore struct {
	store.Store
	nicks map[string]string
}

func (f profileStore) GetProfile(_ context.Context, id string) (domain.Profile, error) {
	n, ok := f.nicks[id]
	if !ok {
		return domain.Profile{}, errors.New("não encontrado")
	}
	return domain.Profile{UserID: id, Nickname: n}, nil
}

func TestSpecParticipantsTrazNomeDosHumanos(t *testing.T) {
	s := &Service{store: profileStore{nicks: map[string]string{"u1": "Ana", "u2": "Beto"}}, log: slog.New(slog.NewTextHandler(io.Discard, nil))}
	got := s.specParticipants(context.Background(), []domain.MatchParticipant{
		{UserID: "u1", CarIndex: 0, Role: domain.RoleDriver},
		{UserID: "u2", CarIndex: 0, Role: domain.RoleGunner},
		{IsBot: true, CarIndex: 1, Role: domain.RoleDriver},
		{UserID: "sumiu", CarIndex: 2, Role: domain.RoleDriver},
	})
	if len(got) != 4 || got[0].Name != "Ana" || got[1].Name != "Beto" {
		t.Fatalf("humanos sem nome: %+v", got)
	}
	if got[2].Name != "" || !got[2].Bot {
		t.Fatalf("bot não deve ter nome: %+v", got[2])
	}
	if got[3].Name != "" {
		t.Fatalf("perfil ausente deve deixar nome vazio: %+v", got[3])
	}
	raw, _ := json.Marshal(got)
	var m []map[string]any
	if err := json.Unmarshal(raw, &m); err != nil {
		t.Fatal(err)
	}
	if m[0]["nome"] != "Ana" {
		t.Fatalf("campo nome ausente no JSON: %s", raw)
	}
	if _, ok := m[2]["nome"]; ok {
		t.Fatalf("bot não deve ter o campo nome: %s", raw)
	}
	if m[0]["car"] == nil || m[0]["role"] == nil || m[0]["bot"] == nil {
		t.Fatalf("campos antigos mudaram: %s", raw)
	}
}
