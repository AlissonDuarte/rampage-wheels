// Comum aos efeitos de tiro. Cada instancia do MultiMesh guarda dados nas quatro colunas
// da transformacao (posicao, velocidade, nascimento...) em vez de uma transformacao:
// escreve-se uma vez por evento e a placa de video anima o resto.
// Saida em alfa pre-multiplicado: um so material faz a borda opaca e o miolo aditivo.
uniform float agora = 0.0;

float metros_por_pixel(float dist, float proj_y, float altura_tela) {
	return 2.0 * dist / (abs(proj_y) * max(altura_tela, 1.0));
}

// some quando encosta na camera, para nao tapar a tela nem a mira
float perto_da_camera(float dist) {
	return smoothstep(0.7, 2.2, dist);
}
