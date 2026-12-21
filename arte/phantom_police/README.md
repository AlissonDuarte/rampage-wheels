# Phantom POLICE

Mesma malha reduzida do Night City (`pivos.npz` e `<peca>.npz` gerados pelos scripts de `../phantom_night_city`), com cor por vértice procedural guiada pela foto da viatura. `montar.py` usa `pintura.py`.

`blender -b --python montar.py -- phantom_police.glb` (rodar na pasta dos `.npz`); ícone: `python -P ../phantom_night_city/icone.py frente.png phantom_police.png`.

77.190 triângulos, 4 materiais (pintura, azul, vermelho, faróis; sem luzes extras). Geometria acrescentada: barra de luzes (36 triângulos), placa plana da porta, letras "POLICE", estrela, número "568", luzinhas e cortes para as bordas da pintura. Os frisos violeta do Night City saíram.

Estimado sem foto: lado direito (cópia do esquerdo, com o texto legível), traseira, lanternas, teto atrás da arma e vidro traseiro.
