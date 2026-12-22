package domain

// MinRankedCars: a partida só vale rank com pelo menos esta quantidade de carros
// com jogador humano (dois humanos no mesmo carro contam um).
const MinRankedCars = 3

func IsRanked(participants []MatchParticipant) bool {
	cars := map[int]bool{}
	for _, p := range participants {
		if !p.IsBot {
			cars[p.CarIndex] = true
		}
	}
	return len(cars) >= MinRankedCars
}
