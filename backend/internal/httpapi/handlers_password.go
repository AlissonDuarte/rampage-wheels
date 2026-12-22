package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strings"

	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/store"
)

type passwordAuth func(ctx context.Context, username, password, deviceID string) (*auth.Session, error)

func (s *Server) handlePasswordAuth(do passwordAuth, okStatus int) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Username string `json:"username"`
			Password string `json:"password"`
			DeviceID string `json:"device_id"`
		}
		r.Body = http.MaxBytesReader(w, r.Body, 4<<10)
		if !decodeJSON(w, r, &req) {
			return
		}
		req.DeviceID = strings.TrimSpace(req.DeviceID)
		if req.DeviceID == "" || len(req.DeviceID) > 128 {
			writeError(w, http.StatusBadRequest, "device_id é obrigatório (até 128 caracteres)")
			return
		}
		session, err := do(r.Context(), req.Username, req.Password, req.DeviceID)
		var banned *auth.ErrBanned
		switch {
		case errors.Is(err, auth.ErrBadUsername), errors.Is(err, auth.ErrBadPassword):
			writeError(w, http.StatusBadRequest, err.Error())
		case errors.Is(err, auth.ErrBadCredentials):
			writeError(w, http.StatusUnauthorized, err.Error())
		case errors.Is(err, store.ErrUsernameTaken):
			writeError(w, http.StatusConflict, err.Error())
		case errors.As(err, &banned):
			writeError(w, http.StatusForbidden, banned.Error())
		case err != nil:
			s.log.Error("falha no login por senha", "err", err)
			writeError(w, http.StatusInternalServerError, "erro interno")
		default:
			writeJSON(w, okStatus, session)
		}
	}
}
