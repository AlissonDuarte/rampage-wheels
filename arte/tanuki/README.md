# Tanuki (5º carro)

Fonte: `tanuki_3d.glb` = `tanuki_v2_obj.glb` do dono (referência `tanuki_v2`); a serra vem de `tanuki_saw_3d`.
Os GLB originais ficam fora do git (`.gitignore`).

Resultado `jogo/modelos/tanuki.glb`: chassi 48 mil triângulos, 4 rodas de 4,5 mil e a torre (lançador de serras,
14 mil) como nó `torre`, que gira. Medidas de corte (centro, escala 5,1, eixos, cubo, raio, torre) no topo de
`montar.py`, que antes descarta faces degeneradas (sem isso o Decimate do Blender não termina).

Na raiz do repositório (Blender 5.3; Python com Pillow, OpenCV e numpy; `W` = pasta de trabalho fora de `jogo`):

```
python -P arte/tanuki/preparar.py arte/tanuki/tanuki_3d.glb W
# PYTHON = caminho do Python com Pillow (o Blender chama para regravar os JPEG)
blender -b --python-exit-code 1 -P arte/tanuki/montar.py -- W jogo/modelos/tanuki.glb
blender -b --python-exit-code 1 -P arte/tanuki/serra.py -- <serra_original.glb> jogo/modelos/serra.glb
blender -b --python-exit-code 1 -P arte/tanuki/mina.py -- jogo/modelos/mina.glb
godot --headless --path jogo --import
# texturas do Tanuki em VRAM com mipmaps e relevo como normal map (mesmo ajuste de arte/phantom_v2/importar.py)
godot --path jogo --position -4000,-4000 --script ../arte/tanuki/icones.gd   # janela fora da tela
```

- `serra.py`: disco de 5 mil triângulos, 1,3 m, eixo em +Y; nomes curtos e sem perfil de cor nas texturas
  (o Godot não extraía a cor sem isso).
- `mina.py`: mina terrestre low poly (354 triângulos), atlas 256² próprio (mostarda gasto com riscos brancos,
  tampa vermelha em dois degraus, alça de metal). A foto de referência não entra na arte.
- `icones.gd`: `menu/tanuki.png` (garagem e kill feed) e `hud/kf3/arma_serra.png`, `arma_mina.png`, `arma_granada.png`.
