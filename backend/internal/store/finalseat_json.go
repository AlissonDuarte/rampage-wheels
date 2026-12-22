package store

import (
	"encoding/json"
	"fmt"
	"math"
)

// UnmarshalJSON aceita contadores inteiros escritos como decimal sem fração ("kills":2.0),
// que é como o JSON do Godot serializa um float. Fração real ("2.5") continua erro.
func (s *FinalSeat) UnmarshalJSON(b []byte) error {
	var raw struct {
		CarIndex      json.Number `json:"car_index"`
		Role          string      `json:"role"`
		Kills         json.Number `json:"kills"`
		Deaths        json.Number `json:"deaths"`
		DistanceM     json.Number `json:"distance_m"`
		DamageDealt   json.Number `json:"damage_dealt"`
		DamageHealed  json.Number `json:"damage_healed"`
		OrbsCollected json.Number `json:"orbs_collected"`
		CarModel      json.Number `json:"car_model"`
		Skin          *string     `json:"skin"`
	}
	if err := json.Unmarshal(b, &raw); err != nil {
		return err
	}
	toInt := func(name string, n json.Number) (int64, error) {
		if n == "" {
			return 0, nil
		}
		if v, err := n.Int64(); err == nil {
			return v, nil
		}
		f, err := n.Float64()
		if err != nil || math.IsNaN(f) || math.IsInf(f, 0) || f != math.Trunc(f) || math.Abs(f) > 1<<53 {
			return 0, fmt.Errorf("campo %s deve ser inteiro", name)
		}
		return int64(f), nil
	}
	var err error
	var car int64
	s.Role = raw.Role
	if car, err = toInt("car_index", raw.CarIndex); err != nil {
		return err
	}
	s.CarIndex = int(car)
	s.CarModel, s.Skin = nil, nil
	if raw.CarModel != "" {
		m, err := toInt("car_model", raw.CarModel)
		if err != nil {
			return err
		}
		mi := int(m)
		s.CarModel = &mi
	}
	if raw.Skin != nil && *raw.Skin != "" {
		s.Skin = raw.Skin
	}
	for _, f := range []struct {
		name string
		n    json.Number
		dst  *int64
	}{
		{"kills", raw.Kills, &s.Kills}, {"deaths", raw.Deaths, &s.Deaths},
		{"distance_m", raw.DistanceM, &s.DistanceM}, {"damage_dealt", raw.DamageDealt, &s.DamageDealt},
		{"damage_healed", raw.DamageHealed, &s.DamageHealed}, {"orbs_collected", raw.OrbsCollected, &s.OrbsCollected},
	} {
		if *f.dst, err = toInt(f.name, f.n); err != nil {
			return err
		}
	}
	return nil
}
