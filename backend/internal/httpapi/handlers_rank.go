package httpapi

import (
	"net/http"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/rank"
)

func (s *Server) handleGetRank(w http.ResponseWriter, r *http.Request) {
	wallets, err := s.store.GetWallets(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	var trophies int64
	for _, wl := range wallets {
		if wl.Currency == domain.CurrencyTrophies {
			trophies = wl.Balance
		}
	}
	writeJSON(w, http.StatusOK, rank.For(trophies))
}
