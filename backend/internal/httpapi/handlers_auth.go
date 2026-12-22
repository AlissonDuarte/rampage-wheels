package httpapi

import (
	"errors"
	"net/http"
	"strings"

	"github.com/clashofcars/backend/internal/auth"
)

func (s *Server) handleGuestLogin(w http.ResponseWriter, r *http.Request) {
	if !s.cfg.AuthGuestEnabled {
		writeError(w, http.StatusForbidden, "convidado desativado: crie uma conta")
		return
	}
	var req struct {
		DeviceID string `json:"device_id"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	req.DeviceID = strings.TrimSpace(req.DeviceID)
	if req.DeviceID == "" || len(req.DeviceID) > 128 {
		writeError(w, http.StatusBadRequest, "device_id é obrigatório (até 128 caracteres)")
		return
	}
	session, err := s.auth.LoginGuest(r.Context(), req.DeviceID)
	if err != nil {
		s.log.Error("falha ao criar sessão guest", "err", err)
		writeError(w, http.StatusInternalServerError, "falha ao criar sessão")
		return
	}
	status := http.StatusOK
	if session.IsNew {
		status = http.StatusCreated
	}
	writeJSON(w, status, session)
}

func (s *Server) handleAppleLogin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		IdentityToken string `json:"identity_token"`
		Nonce         string `json:"nonce"`
		DeviceID      string `json:"device_id"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	session, err := s.auth.LoginApple(r.Context(), req.IdentityToken, req.Nonce, req.DeviceID)
	if err != nil {
		if errors.Is(err, auth.ErrAppleNotImplemented) {
			writeError(w, http.StatusNotImplemented, "Sign in with Apple ainda não implementado")
			return
		}
		writeError(w, http.StatusUnauthorized, "falha na autenticação Apple")
		return
	}
	status := http.StatusOK
	if session.IsNew {
		status = http.StatusCreated
	}
	writeJSON(w, status, session)
}

func (s *Server) handleRefresh(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.RefreshToken == "" {
		writeError(w, http.StatusBadRequest, "refresh_token é obrigatório")
		return
	}
	pair, err := s.auth.Refresh(r.Context(), req.RefreshToken)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "refresh token inválido ou expirado")
		return
	}
	writeJSON(w, http.StatusOK, pair)
}

func (s *Server) handleLogout(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	_ = s.auth.Logout(r.Context(), req.RefreshToken)
	w.WriteHeader(http.StatusNoContent)
}
