# Phantom Night City e POLICE (modelos texturizados do dono)

Fontes: `phantom_night_city_skin_v2.glb` e `phantom_police.glb` (~2 M triângulos, albedo e metal/rugosidade 4096).
Cor original sem repintar (albedo reduzido para 2048), relevo assado da malha de 2 M na própria UV,
emissivo mascarado só no que já é luz na textura. Cerca de 82 mil triângulos cada.
Substitui `arte/phantom_night_city` e `arte/phantom_police` (mantidos como histórico).

Na raiz do repositório (Blender 5.3; Python com Pillow e OpenCV; `W` = pasta de trabalho fora de `jogo`):

```
python -P arte/phantom_v2/preparar.py night ORIGINAL.glb W/night
blender -b --python-exit-code 1 -P arte/phantom_v2/montar.py -- night W/night jogo/modelos/phantom_night_city.glb
# idem com "police" e phantom_police.glb
godot --headless --path jogo --import
python -P arte/phantom_v2/importar.py
godot --headless --path jogo --import
godot --path jogo --script ../arte/phantom_v2/icone.gd
```
