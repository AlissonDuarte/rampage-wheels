package httpapi

import (
	"crypto/rand"
	"net/http"
	"strings"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store"
)

const codeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

func generateCode() string {
	const n = 6
	b := make([]byte, n)
	_, _ = rand.Read(b)
	out := make([]byte, n)
	for i := range b {
		out[i] = codeAlphabet[int(b[i])%len(codeAlphabet)]
	}
	return string(out)
}

func (s *Server) handleCreateParty(w http.ResponseWriter, r *http.Request) {
	uid := userID(r)
	var party domain.Party
	var err error
	for attempt := 0; attempt < 5; attempt++ {
		party, err = s.store.CreateParty(r.Context(), uid, generateCode())
		if err == nil {
			break
		}
		if !strings.Contains(err.Error(), "unique") && !strings.Contains(err.Error(), "duplicate") {
			writeStoreError(w, err)
			return
		}
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "não foi possível criar a party")
		return
	}
	writeJSON(w, http.StatusCreated, party)
}

func (s *Server) handleGetParty(w http.ResponseWriter, r *http.Request) {
	p, members, err := s.store.GetPartyByUser(r.Context(), userID(r))
	if err != nil {
		if err == store.ErrNotFound {
			writeJSON(w, http.StatusOK, map[string]any{"party": nil})
			return
		}
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"party": p, "members": members})
}

func (s *Server) handleJoinParty(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Code string `json:"code"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	code := strings.ToUpper(strings.TrimSpace(req.Code))
	if code == "" {
		writeError(w, http.StatusBadRequest, "code é obrigatório")
		return
	}
	p, err := s.store.GetPartyByCode(r.Context(), code)
	if err != nil {
		if err == store.ErrNotFound {
			writeError(w, http.StatusNotFound, "party não encontrada")
			return
		}
		writeStoreError(w, err)
		return
	}
	if err := s.store.JoinParty(r.Context(), p.ID, userID(r)); err != nil {
		writeError(w, http.StatusConflict, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, p)
}

func (s *Server) handleLeaveParty(w http.ResponseWriter, r *http.Request) {
	p, _, err := s.store.GetPartyByUser(r.Context(), userID(r))
	if err != nil {
		if err == store.ErrNotFound {
			writeError(w, http.StatusNotFound, "você não está em uma party")
			return
		}
		writeStoreError(w, err)
		return
	}
	if err := s.store.LeaveParty(r.Context(), p.ID, userID(r)); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "left"})
}

func (s *Server) handlePartyReady(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Ready bool `json:"ready"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	p, _, err := s.store.GetPartyByUser(r.Context(), userID(r))
	if err != nil {
		if err == store.ErrNotFound {
			writeError(w, http.StatusNotFound, "você não está em uma party")
			return
		}
		writeStoreError(w, err)
		return
	}
	if err := s.store.SetPartyReady(r.Context(), p.ID, userID(r), req.Ready); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ready": req.Ready})
}
