"""Cores da viatura POLICE (RGB linear) por zona, no espaco do GLB original: y cima, z frente."""
import numpy as np
BRANCO=(.72,.73,.76); PRETO=(.006,.0065,.008); CHUMBO=(.035,.038,.048); GRAFITE=(.016,.018,.023)
ACO=(.085,.092,.11); OURO=(.62,.33,.025); AZUL=(.012,.09,.9); VERMELHO=(.8,.008,.006)
AMBAR=(1.,.36,.015); LUZ=(.95,.93,.86)
BORRACHA=(.005,.005,.0058); LATAO=(.16,.09,.02)

def pintar(nome,v,f,pivo):
    x,y,z=v.T
    a=abs(x+.012)
    c=np.empty_like(v,dtype=float)
    if nome=='chassi':
        c[:]=PRETO
    elif nome.startswith('roda'):
        r=np.hypot(y-pivo[1],z-pivo[2])
        c[:]=BORRACHA
        c[(r<.111)&(a>.407)]=CHUMBO
        c[(r<.049)&(a>.412)]=ACO
        c[(r>.094)&(r<.108)&(a>.421)]=ACO
    elif nome=='canos':
        c[:]=GRAFITE
        c[(z>.32)|((z>.167)&(z<.196))|(z<.083)]=CHUMBO
        c[z>.365]=PRETO
    elif nome=='arma_d':
        c[:]=GRAFITE
        c[(a>.13)&(y<.53)]=BRANCO
        c[(y>.568)&(a>.09)&(z<-.11)]=LATAO
    else:
        c[:]=GRAFITE
        c[y<.4]=CHUMBO
    return c

def zonas(v,t,cores):
    """Chassi: uma cor por face (bordas nitidas nos cortes feitos antes)."""
    p=v[t]
    x,y,z=p.mean(axis=1).T
    a=abs(x+.012)
    n=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
    n/=np.maximum(1e-12,np.linalg.norm(n,axis=1,keepdims=True))
    c=np.empty((len(t),3)); c[:]=PRETO
    arco=np.minimum(np.hypot(z-.497,y+.193),np.hypot(z+.45,y+.193))
    # portas, teto e colunas brancos; faixa preta da palavra POLICE na porta
    porta=(a>.22)&(z>-.17)&(z<.245)&(y>-.105)&(y<.176)
    c[porta]=BRANCO
    c[porta&(y>0)&(y<.078)]=PRETO
    c[(y>.176)&(z>-.56)&(z<.305)]=BRANCO
    # faixa branca central no capo
    c[(a<.095)&(y>.03)&(z>.3)&(z<.8)&(n[:,1]>.05)]=BRANCO
    # soleira e saias
    c[y<-.105]=GRAFITE
    # para-lamas
    c[(a>.34)&(arco<.32)&(y>-.09)&(arco>.2)]=CHUMBO
    c[(a>.385)&(arco>.251)&(arco<.262)]=ACO
    # para-choque e garras
    c[(z>.809)&(y<-.03)]=CHUMBO
    c[(z>.88)&(y<-.09)]=ACO
    # grade, difusor e cavidades
    c[(a<.18)&(z>.843)&(y<.101)&(y>.003)]=PRETO
    c[(z<-.7)&(y<-.03)&(y>-.12)&(a<.235)]=BORRACHA
    # aerofolio preto e estepe
    c[(z<-.59)&(y>.202)]=GRAFITE
    estepe=(z<-.745)&(a<.195)&(y>-.066)
    rad=np.hypot(a,y-.131)
    c[estepe]=BORRACHA
    c[estepe&(rad<.103)]=CHUMBO
    # vidros escuros com caixilhos
    lado=(a>.239)&(a<.339)&(y>.177)&(y<.292)&(z>-.419)&(z<.198)&(abs(n[:,0])>.74)
    janela=lado&(z>-.17)&(z<.345-.881*y)
    vigia=lado&(z<-.239)&(z>-.62+.97*y)&(y>.176-.19*(z+.23))
    frente=(a<.279)&(z>.12)&(z<.303)&(y>.212)&(y<.307)&(n[:,2]>.32)
    tras=(a<.235)&(z<-.325)&(z>-.56)&(y>.225)&(y<.321)&(n[:,1]>-.2)
    c[janela|vigia|frente|tras]=(.008,.012,.022)
    for h in [.18,.232,.286]:
        c[lado&(z>-.18)&(abs(y-h)<.006)]=CHUMBO
    cores[:]=c[:,None,:]
