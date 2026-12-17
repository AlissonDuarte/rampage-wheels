package httpapi

import (
	"net/http"
	"strings"

	"github.com/clashofcars/backend/internal/domain"
)

func (s *Server) handleGetProfile(w http.ResponseWriter, r *http.Request) {
	p, err := s.store.GetProfile(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

func (s *Server) handleUpdateProfile(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Nickname *string `json:"nickname"`
		Avatar   *string `json:"avatar"`
		Country  *string `json:"country"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	cur, err := s.store.GetProfile(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	nickname := cur.Nickname
	avatar := cur.Avatar
	country := cur.Country
	if req.Nickname != nil {
		n := strings.TrimSpace(*req.Nickname)
		if len(n) < 3 || len(n) > 20 {
			writeError(w, http.StatusBadRequest, "apelido deve ter entre 3 e 20 caracteres")
			return
		}
		nickname = n
	}
	if req.Avatar != nil {
		avatar = *req.Avatar
	}
	if req.Country != nil {
		country = *req.Country
	}
	p, err := s.store.UpdateProfile(r.Context(), userID(r), nickname, avatar, country)
	if err != nil {
		if strings.Contains(err.Error(), "apelido") {
			writeError(w, http.StatusConflict, err.Error())
			return
		}
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

func (s *Server) handleGetStats(w http.ResponseWriter, r *http.Request) {
	st, err := s.store.GetStats(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, st)
}

func (s *Server) handleGetWallet(w http.ResponseWriter, r *http.Request) {
	ws, err := s.store.GetWallets(r.Context(), userID(r))
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"wallets": ws})
}

func (s *Server) handleListCars(w http.ResponseWriter, r *http.Request) {
	cars, err := s.store.ListCars(r.Context())
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"cars": cars})
}

func (s *Server) handleListGarage(w http.ResponseWriter, r *http.Request) {
	uid := userID(r)
	all, err := s.store.ListCars(r.Context())
	if err != nil {
		writeStoreError(w, err)
		return
	}
	owned, err := s.store.ListPlayerCars(r.Context(), uid)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	ownedMap := map[string]domain.PlayerCar{}
	for _, pc := range owned {
		ownedMap[pc.CarID] = pc
	}
	type garageCar struct {
		CarID      string `json:"car_id"`
		Name       string `json:"name"`
		Stats      map[string]any `json:"stats"`
		Unlocked   bool   `json:"unlocked"`
		Equipped   bool   `json:"equipped"`
		UnlockedAt string `json:"unlocked_at,omitempty"`
	}
	out := make([]garageCar, 0, len(all))
	for _, c := range all {
		gc := garageCar{CarID: c.ID, Name: c.Name, Stats: c.Stats}
		if pc, ok := ownedMap[c.ID]; ok {
			gc.Unlocked = true
			gc.Equipped = pc.Equipped
			gc.UnlockedAt = pc.UnlockedAt.Format("2006-01-02T15:04:05Z07:00")
		}
		out = append(out, gc)
	}
	writeJSON(w, http.StatusOK, map[string]any{"garage": out})
}

func (s *Server) handleEquipCar(w http.ResponseWriter, r *http.Request) {
	var req struct {
		CarID string `json:"car_id"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.CarID == "" {
		writeError(w, http.StatusBadRequest, "car_id é obrigatório")
		return
	}
	if err := s.store.EquipCar(r.Context(), userID(r), req.CarID); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"equipped": req.CarID})
}
