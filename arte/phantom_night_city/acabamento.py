"""Night City. Acabamento em RGB linear por painel no espaço original do GLB."""
import numpy as np

def acabamento(nome, v, f, foto, pivo):
    # A iluminação vem da cena. Reaproveitar apenas a luminância limitada da
    # projeção, sem crominância nem reflexos localizados nas chapas maiores.
    lum = np.clip(foto @ [.23, .64, .13], .005, .085)
    x,y,z = v.T
    a = abs(x+.012)
    c = np.empty_like(v, dtype=float)
    ferro = np.array([.068,.077,.111])
    preto = np.array([.004,.0045,.009])
    borracha = np.array([.006,.0065,.010])
    if nome == 'chassi':
        # Mesma paleta nos dois lados, sem transportar sombras de um para outro.
        c[:] = [.016,.019,.035]
        c *= (1 + .20*np.clip((y-.08)/.26,-1,1))[:,None]
        c[y<-.06] = [.011,.013,.023]
        c[(y<-.16)&(z<.76)] = preto
        # Proteção da caixa de roda e abas das tomadas de ar
        arco = np.minimum(np.hypot(z-.497,y+.193),np.hypot(z+.45,y+.193))
        c[(a>.363)&(arco<.32)&(y>-.09)] = [.033,.038,.067]
        c[(a>.385)&(arco>.251)&(arco<.26)] = ferro
        c[(a>.171)&(a<.275)&(z>.36)&(z<.58)&(y>.199)] = [.007,.008,.016]
        c[(a<.18)&(z>.843)&(y<.101)&(y>.003)] = preto
        c[(z>.809)&(y<-.03)] = [.025,.027,.045]
        c[(z>.88)&(y<-.09)] = [.037,.041,.068]
        c[(a>.31)&(z<-.153)&(z>-.262)&(y<.065)&(y>-.05)] = preto
        c[(a>.35)&(abs(y+.143)<.057)&(abs(z)<.26)] = [.033,.025,.068]
        # Aerofólio, cavidades das lanternas, difusor e roda sobressalente.
        wing = (z<-.59)&(y>.202)
        c[wing] = [.027,.032,.055]
        c[wing&(a>.316)] = [.044,.048,.077]
        c[(z<-.69)&(a>.245)&(y>.032)&(y<.114)] = preto
        c[(z<-.7)&(y<-.03)&(y>-.12)&(a<.235)] = preto
        spare = (z<-.745)&(a<.195)&(y>-.066)
        rad = np.hypot(a,y-.131)
        c[spare] = borracha
        c[spare&(rad<.103)] = preto
        c[spare&(rad<.1)&(z<-.88)] = ferro
        # Uma faixa suave no centro do capô e no teto em vez dos reflexos da foto.
        c[(a<.172)&(y>.122)&(z>.306)] *= .79
        c[(a<.205)&(y>.323)&(z<.12)] *= .84
        # Arestas convexas recebem desgaste discreto. As faces planas ficam lisas.
        t=v[f]
        n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])
        n/=np.maximum(1e-12,np.linalg.norm(n,axis=1,keepdims=True))
        avg=np.zeros_like(v)
        np.add.at(avg,f.ravel(),np.repeat(n,3,axis=0))
        count=np.maximum(1,np.bincount(f.ravel(),minlength=len(v)))
        edge=np.clip((1-np.linalg.norm(avg,axis=1)/count-.085)*3,0,1)
        # Grafite, nao preto chapado: levanta as chapas e mantem cavidades escuras.
        chapa=c.max(axis=1)>preto[2]+.001
        c[chapa]*=[1.85,1.75,1.55]
        c+=edge[:,None]*(.010+.085*lum[:,None])*[.9,.95,1.1]
    elif nome.startswith('roda'):
        r=np.hypot(y-pivo[1],z-pivo[2])
        c[:] = borracha
        c[r>.18] *= .7
        c[(r<.12)&(a>.36)] = preto
        c[(r<.111)&(a>.407)] = ferro*.74
        c[(r<.049)&(a>.412)] = ferro*1.5
        c[(r>.094)&(r<.108)&(a>.421)] = ferro*1.8
    else:
        c[:] = [.021,.024,.043]
        c*= (.87+4*lum)[:,None]
        if nome=='canos':
            bands=(z>.32)|((z>.167)&(z<.196))|(z<.083)
            c[bands] = ferro
            c[z>.365] *= .32
        elif nome=='arma_d':
            c[(a>.13)&(y<.53)] = [.037,.028,.066]
            c[(y>.568)&(a>.09)&(z<-.11)] = [.13,.075,.036]
            c[(y>.569)&(z>-.04)] = ferro*.68
        else:
            c[y<.4]=ferro*.7
    if nome!='chassi' and not nome.startswith('roda'):
        c*=[1.5,1.45,1.3]
    elif nome.startswith('roda'):
        c[r<=.111]*=1.35
    return c

def vidros(v,f,cores):
    # Cor por canto para não borrar os caixilhos ao compartilhar vértices.
    t=v[f]
    x,y,z=t.mean(axis=1).T
    a=abs(x+.012)
    n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])
    n/=np.maximum(1e-12,np.linalg.norm(n,axis=1,keepdims=True))
    lateral=(a>.239)&(a<.339)&(y>.177)&(y<.292)&(z>-.419)&(z<.198)&(abs(n[:,0])>.74)
    janela=lateral&(z>-.17)&(z<.345-.881*y)
    vigia=lateral&(z<-.239)&(z>-.62+.97*y)&(y>.176-.19*(z+.23))
    frente=(a<.279)&(z>.12)&(z<.303)&(y>.212)&(y<.307)&(n[:,2]>.32)
    tras=(a<.235)&(z<-.325)&(z>-.56)&(y>.225)&(y<.321)&(n[:,2]<-.17)
    cores[janela|vigia]=[.030,.012,.085]
    cores[frente|tras]=[.022,.012,.068]
    for h in [.18,.232,.286]:
        barra=lateral&(z>-.18)&(abs(y-h)<.006)
        cores[barra]=[.085,.090,.125]
    cores[(z<-.735)&(y<.112)&(y>.032)&(a>.271)&(a<.35)]=[.006,.003,.018]

