# Razor Punk

O modelo fornecido tem 1.994.582 triângulos, UV e dois mapas PNG de 4096². Conservar a cor original, reduzir metal e aspereza para 1024² e aumentar o piso da aspereza evita que o reflexo das luminárias apague o grafite. A compressão de vídeo usa S3TC e ETC2 com mipmaps.

A partir da raiz do repositório, com Blender 5.3 e Pillow, use caminhos absolutos para a fonte e os intermediários, fora de jogo.

```
blender -b --python-exit-code 1 -P arte/razor_punk/dec.py -- ORIGINAL.glb LOW.blend
blender -b --python-exit-code 1 -P arte/razor_punk/build.py -- LOW.blend RAW.glb
python -P arte/tanque_urutu_3d/fixjpg.py RAW.glb jogo/modelos/razor_punk.glb
godot --headless --path jogo --import
godot --headless --path jogo --fixed-fps 60 --script res://testes/skins.gd
```

A carroceria mede 5,398 m. O corte geométrico mantém as rodas em seus eixos e os dois bicos como filhos da torre. A malha inclui dois tubos altos por lado. O terceiro tubo da ilustração não tem saída independente no modelo. As correntes, arames e letras seguem o detalhe disponível no GLB. A troca é visual e mantém a cápsula e a suspensão do Razor.
