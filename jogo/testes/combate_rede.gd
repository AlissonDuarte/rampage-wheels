## Dois WebSockets reais: dano/abate/respawn/placar vem do servidor.
extends "res://testes/servidor.gd"
func _testar() -> void:
	if not await _subir(2, {"vazio_s": 1, "bases": [0, 0]}):
		ver(false, "servidor pronto")
		return
	var a := conectar("tok-0", PARTIDA, "&modelo=2&skin=night_city")
	var b := conectar("tok-1", PARTIDA, "&modelo=2&skin=police")
	ver(await esperar(func(): return a.snaps > 0 and b.snaps > 0, 6.0), "dois clientes recebem estado autoritativo")
	if a.snaps == 0 or b.snaps == 0:
		print(FileAccess.get_file_as_string(arq_log))
		return
	await pausa(0.5)
	var vida: float = b.carro(1).vida
	b.ws.send_text(JSON.stringify({"type": "damage", "data": {"car": 0, "dano": 999999}}))
	b.ws.send_text(JSON.stringify({"type": "finish", "data": {"kills": 999}}))
	b.ws.send_text(JSON.stringify({"type": "state", "data": {"vida": 999999, "morto": false}}))
	await pausa(0.2)
	ver(b.carro(1).vida == vida and a.carro(0).vida == vida, "dano/vida/resultado enviados pelo cliente ignorados")
	a.comando = {"tiro": true}
	ver(await esperar(func(): return float(b.carro(1).vida) < vida, 5.0), "intencao de tiro causa dano calculado no servidor")
	ver(await esperar(func(): return bool(b.carro(1).morto), 12.0), "servidor decide morte")
	a.comando = {}
	a.ws.send_text(JSON.stringify({"type": "input", "data": {"seq": a.seq + 1, "tiro": false}}))
	a.seq += 1
	await pausa(0.2)
	ver(a.carro(1).morto and b.carro(1).morto, "ambos veem a morte")
	var placar: Array = b.snap.get("placar", [])
	ver(placar.size() == 2 and placar[0].kills == 1 and placar[0].saldo == 2 and placar[1].deaths == 1 and placar[1].saldo == -1, "placar +2/-1 vem do servidor")
	ver(await esperar(func(): return not bool(b.carro(1).morto), 7.0), "respawn decidido pelo servidor")
	ver(b.carro(1).vida == vida and b.carro(1).geracao == 1, "respawn restaura vida e avanca geracao")
	a.ws.close()
	b.ws.close()
	await esperar(func(): return not OS.is_process_running(pid), 5.0)
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt, "servidor sem erro de script")
	if falhas:
		print(log_txt)
