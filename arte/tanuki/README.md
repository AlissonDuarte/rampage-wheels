# Tanuki (5º carro)

Fonte: `tanuki_3d.glb` do dono (1.990.698 triângulos, uma peça só, cor e metal/rugosidade 4096²) e a ilustração
`tanuki_base.jpeg`. O GLB original (64 MB) fica fora do git (`.gitignore`); guarde a cópia junto deste README para refazer.

Resultado `jogo/modelos/tanuki.glb`: 79.997 triângulos (chassi 62 mil + 4 rodas de 4,5 mil). As rodas saem da
malha por raio em volta do cubo (eixos em z +0,3725 e −0,4768, cubo em y −0,225, raio 0,199; a linha de centro
da fonte está em x −0,03). Cor (2048), metal/rugosidade (1024), emissivo dos faróis (512) e relevo (2048) são
reprojetados da malha de 2 M na UV da reduzida, como no Phantom v2, para as linhas não entortarem.
Escala 2,95: 5,0 m de comprimento, rodas de 0,565 m.

Na raiz do repositório (Blender 5.3; Python com Pillow, OpenCV e numpy; `W` = pasta de trabalho fora de `jogo`):

```
python -P arte/tanuki/preparar.py arte/tanuki/tanuki_3d.glb W
# PYTHON = caminho do Python com Pillow (o Blender chama para regravar os JPEG)
blender -b --python-exit-code 1 -P arte/tanuki/montar.py -- W jogo/modelos/tanuki.glb
blender -b --python-exit-code 1 -P arte/tanuki/mina.py -- jogo/modelos/mina.glb
godot --headless --path jogo --import
# texturas do Tanuki em VRAM com mipmaps e relevo como normal map (mesmo ajuste de arte/phantom_v2/importar.py)
godot --path jogo --position -4000,-4000 --script ../arte/tanuki/icones.gd   # janela fora da tela
python -P arte/tanuki/som_motor.py WWS_FSRTarpan239Dvanstarting.ogg WWS_FSRTarpan239Dvandriving.ogg jogo/sons
```

- `mina.py`: mina terrestre low poly (354 triângulos), atlas 256² próprio (mostarda gasto com riscos brancos,
  tampa vermelha em dois degraus, alça de metal). A foto de referência não entra na arte.
- `icones.gd`: `menu/tanuki.png` (garagem e kill feed) e `hud/kf3/arma_mina.png`, `arma_granada.png`.
- `som_motor.py`: motor de caminhonete diesel antiga (FSR Tarpan 239D), CC BY 4.0, créditos em `jogo/sons/CREDITOS.md`.
