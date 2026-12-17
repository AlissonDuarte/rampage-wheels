package httpapi

import (
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"

	"github.com/clashofcars/backend/internal/store"
)

func (s *Server) handleListFriends(w http.ResponseWriter, r *http.Request) {
	friends, err := s.store.ListFriends(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"friends": friends})
}

func (s *Server) handleListRequests(w http.ResponseWriter, r *http.Request) {
	reqs, err := s.store.ListIncomingRequests(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"requests": reqs})
}

func (s *Server) handleSendFriendRequest(w http.ResponseWriter, r *http.Request) {
	var req struct {
		UserID   string `json:"user_id"`
		Nickname string `json:"nickname"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	target := strings.TrimSpace(req.UserID)
	if target == "" && strings.TrimSpace(req.Nickname) != "" {
		u, err := s.store.FindUserByNickname(r.Context(), strings.TrimSpace(req.Nickname))
		if err != nil {
			if err == store.ErrNotFound {
				writeError(w, http.StatusNotFound, "apelido não encontrado")
				return
			}
			writeStoreError(w, err)
			return
		}
		target = u.ID
	}
	if target == "" {
		writeError(w, http.StatusBadRequest, "informe user_id ou nickname")
		return
	}
	fr, err := s.store.SendFriendRequest(r.Context(), userID(r), target)
	if err != nil {
		if strings.Contains(err.Error(), "si mesmo") {
			writeError(w, http.StatusBadRequest, err.Error())
			return
		}
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, fr)
}

func (s *Server) handleAcceptRequest(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if err := s.store.AcceptFriendRequest(r.Context(), id, userID(r)); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "accepted"})
}

func (s *Server) handleRejectRequest(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if err := s.store.RejectFriendRequest(r.Context(), id, userID(r)); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "rejected"})
}

func (s *Server) handleRemoveFriend(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if err := s.store.RemoveFriend(r.Context(), userID(r), id); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "removed"})
}
