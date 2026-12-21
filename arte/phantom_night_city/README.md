# Phantom Night City

O GLB de entrada tem uma peça contínua com 1.998.810 triângulos e não traz UV, textura nem normais. O carro pronto ocupa 3.281.428 bytes e tem 78.717 triângulos, com pintura grafite fosca por painel (`acabamento.py`), vidros escuros com caixilhos por canto de face e detalhes emissivos sem reflexos/areia assados da foto. Todos os componentes vêm dessa malha. Os frisos luminosos, lanternas traseiras duplas, aros, ponteiras, cones de cubo, reforços nas articulações e os interiores das bocas foram detalhados na montagem. A quantidade de garras segue o GLB, que difere da foto.

| Nó | Triângulos no GLB |
|---|---:|
| chassi | 44.573 |
| torre | 2.097 |
| arma_d | 6.213 |
| canos | 7.031 |
| roda_fe | 4.665 |
| roda_fd | 4.632 |
| roda_te | 4.744 |
| roda_td | 4.762 |

A pintura usa a referência frontal esquerda, com ajuste de perspectiva por pontos de controle. A sobreposição das silhuetas antes da correção local é de aproximadamente 90% (IoU entre máscaras estimadas). O mapa de profundidade da malha reduzida descarta amostras ocultas. A lateral direita reflete as cores da esquerda. A parte traseira, o interior e áreas sem referência usam estimativas com menor peso das amostras distantes. A iluminação da arena ainda produz reflexos quentes. As linhas de emissão são geometria fina com um material compartilhado, sem luzes extras. A chama de turbo mantém a cor do jogo.

A frente aponta para −Z no Godot. A arma única usa a hierarquia `torre > arma_d > canos`. A origem do disparo fica a 1,26 m à frente do pivô da torre. O carro tem 5,32 m de comprimento incluindo o estepe e as garras. A colisão, a física e o raio de giro das rodas continuam definidos pelo Phantom base.

## Reprodução

Execute em uma pasta temporária vazia, com Python 3.13, NumPy, SciPy, OpenCV, Pillow e Blender 5.3. Defina `$arte` para a pasta deste documento, `$fonte` para a pasta do GLB e da foto e `$blender` para o executável. A pintura e a geometria de iluminação são específicas destas entradas.

```powershell
python -P "$arte/ler.py" "$fonte/phantom_night_city_skin.glb"
python -P "$arte/camera.py" "$fonte/phantom_night_city.jpeg"
& $blender -b --python-exit-code 1 --python "$arte/reduzir.py"
python -P "$arte/projecao.py"
python -P "$arte/pintar.py" "$fonte/phantom_night_city.jpeg"
& $blender -b --python-exit-code 1 --python "$arte/montar.py" -- phantom_night_city.glb
python -P "$arte/icone.py" frente.png phantom_night_city.png
```

Confira os renders e copie o GLB para `jogo/modelos` e o ícone para `jogo/menu/skins`. Importe no Godot e rode `--headless --fixed-fps 60 --path jogo --script res://testes/skins.gd`. O passo fixo mantém as animações sincronizadas com os quadros do teste.