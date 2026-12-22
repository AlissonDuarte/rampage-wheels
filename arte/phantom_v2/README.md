# Phantom Night City e POLICE (modelos texturizados do dono)

Fontes: `phantom_night_city_skin_v2.glb` e `phantom_police.glb` (~2 M triângulos, albedo e metal/rugosidade 4096).
Cor original sem repintar nem filtrar: albedo (2048), metal/rugosidade, emissivo (só o que já é luz na
textura) e relevo são reprojetados da malha de 2 M na UV da reduzida, para as linhas não entortarem. Cerca de 82 mil triângulos cada.
O jogo usa só albedo e emissivo: `material.py` tira o mapa de metal/rugosidade (quase um espelho) e o relevo, que juntos
espalhavam pontos brancos pela lataria, e fixa rugosidade 0,52 e metal 0,12.
Substitui `arte/phantom_night_city` e `arte/phantom_police` (mantidos como histórico).

Na raiz do repositório (Blender 5.3; Python com Pillow e OpenCV; `W` = pasta de trabalho fora de `jogo`):

```
python -P arte/phantom_v2/preparar.py night ORIGINAL.glb W/night
# PYTHON = caminho do Python com Pillow (o Blender chama para salvar os JPEG)
blender -b --python-exit-code 1 -P arte/phantom_v2/montar.py -- night W/night jogo/modelos/phantom_night_city.glb
# idem com "police" e phantom_police.glb; depois, uma vez so:
python -P arte/phantom_v2/material.py
godot --headless --path jogo --import
python -P arte/phantom_v2/importar.py
godot --headless --path jogo --import
godot --path jogo --script ../arte/phantom_v2/icone.gd
```
