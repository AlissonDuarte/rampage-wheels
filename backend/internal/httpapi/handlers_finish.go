package httpapi

import (
	"crypto/subtle"
	"errors"
	"github.com/clashofcars/backend/internal/scoring"
	"github.com/clashofcars/backend/internal/store"
	"github.com/go-chi/chi/v5"
	"net/http"
	"regexp"
	"strings"
)

var uuidRe = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)

func (s *Server) handleFinishMatch(w http.ResponseWriter, r *http.Request) {
	if s.cfg.MatchServerToken == "" {
		writeError(w, http.StatusServiceUnavailable, "encerramento desabilitado")
		return
	}
	h := r.Header.Get("Authorization")
	token := strings.TrimPrefix(h, "Bearer ")
	if token == h || subtle.ConstantTimeCompare([]byte(token), []byte(s.cfg.MatchServerToken)) != 1 {
		writeError(w, http.StatusUnauthorized, "credencial de serviço inválida")
		return
	}
	var req struct {
		Participants []store.FinalSeat `json:"participants"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	// Só existe encerramento para partida criada pela fila ou por sala (id uuid no banco);
	// id de partida local ou qualquer outra coisa é "não encontrada", nunca erro interno.
	if !uuidRe.MatchString(chi.URLParam(r, "id")) {
		writeError(w, http.StatusNotFound, "partida não encontrada")
		return
	}
	cfg, err := scoring.LoadConfig()
	if err != nil {
		s.log.Error("configuração de pontuação inválida", "error", err)
		writeError(w, 500, "configuração inválida")
		return
	}
	already, err := s.store.FinishMatch(r.Context(), chi.URLParam(r, "id"), req.Participants, cfg)
	matchID := chi.URLParam(r, "id")
	if errors.Is(err, store.ErrMatchClosed) {
		s.log.Warn("finish recusado: partida fechada", "match", matchID)
		writeError(w, http.StatusConflict, "partida não está aberta")
		return
	}
	if errors.Is(err, store.ErrInvalidResult) {
		s.log.Warn("finish recusado: resultado inválido", "match", matchID)
		writeError(w, 400, "resultado inválido")
		return
	}
	if err != nil {
		writeStoreError(w, err)
		return
	}
	s.log.Info("resultado da partida gravado", "match", matchID, "already_finished", already)
	writeJSON(w, 200, map[string]bool{"already_finished": already})
}
