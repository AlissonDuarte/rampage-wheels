"""Pintura no espaço linear, a partir do lado visível e de sua reflexão."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from projecao import camera, cv2, np, p, pivos, cKDTree, RBFInterpolator
# Ajuste local da foto (x,y modelo -> x,y foto) nos detalhes que não são idênticos no GLB.
marcas=np.array([
[924,239,912,237],[1071,212,1057,206],[1238,275,1230,267],[1300,135,1260,130],
[1149,343,1146,339],[970,350,970,352],[1149,378,1157,377],[896,388,898,388],
[821,454,814,478],[1154,528,1130,548],[1281,531,1272,534],[1220,431,1217,430],
[1350,397,1335,395],[1374,508,1379,500],[1540,391,1575,390],[1550,500,1588,488],
[1440,528,1468,515],[1500,713,1534,724],[1505,822,1523,844],[1275,709,1294,706],
[1375,660,1358,664],[1392,584,1391,589],[1367,767,1410,765],[1233,783,1234,822],
[1114,946,1106,938],[985,717,989,713],[1193,735,1195,726],[1099,595,1098,596],
[1002,554,1006,574],[804,551,806,573],[686,515,683,539],[578,672,582,669],
[505,580,483,588],[460,634,457,642],[721,765,729,771],[855,718,835,717],
[938,739,921,741],[897,839,870,846],[934,891,902,888],[946,994,932,1004],
[851,1041,847,1032],[719,1025,737,1042],[568,996,502,997],[422,902,400,879],[402,800,372,831]])
def pintar():
    D=np.load('depth.npy')
    V=np.load('original.npz')['V']
    I=camera.img(sys.argv[1])[:,:,::-1].copy()
    # Amostrar em alta, preservando reflexos frios. As faixas luminosas têm
    # geometria própria para não se espalharem pelas faces grandes da redução.
    field=RBFInterpolator(marcas[:,:2],marcas[:,2:]-marcas[:,:2],smoothing=400)
    gy,gx=np.mgrid[0:1153:12,0:2049:12]
    warp=field(np.c_[gx.ravel(),gy.ravel()]).reshape(gx.shape+(2,)).astype('f')
    warp=cv2.resize(warp,(2048,1152))
    q=camera.proj(V,p)
    X,Y=q[:,:2].round().astype(int).T
    px,py=np.int32(np.rint(q[:,:2]+warp[Y,X])).T
    sample=cv2.GaussianBlur(I,(5,5),1.1)[py,px]/255.
    r,g,b=sample.T
    fundo=(r>b*1.48+.035)&(r>.39)
    ok=np.isfinite(D[Y,X])&(np.abs(q[:,2]-D[Y,X])<.007)&~fundo
    # Remover a luz alaranjada da areia sem puxar a lataria para cor uniforme.
    l=sample @ [.23,.64,.13]
    quente=np.clip((r-b)*6+.1,0,.94)
    sample+=(l[:,None]*[.93,.94,1.1]-sample)*quente[:,None]
    glow=np.clip((b-g-.09)*4,0,1)*np.clip((b-.38)*4,0,1)
    sample*=1-glow[:,None]*.54
    sample=np.minimum(sample,.68)
    # sRGB -> linear antes da interpolação.
    C=np.where(sample<=.04045,sample/12.92,((sample+.055)/1.055)**2.4)
    for nome in pivos:
        d=np.load(nome+'.npz')
        v=d['V']
        vi=d['vi']
        if nome in ['roda_fd','roda_td']:
            vi=np.load(nome[:-1]+'e.npz')['vi']
        ids=vi[ok[vi]]
        P=v.copy()
        if nome not in ('arma_d','canos','torre'):
            P[:,0]=abs(P[:,0]+.012)-.012
        tree=cKDTree(V[ids])
        dist,j=tree.query(P,k=4)
        w=1/(dist+.0008);w/=w.sum(1,keepdims=True)
        col=(C[ids[j]]*w[:,:,None]).sum(1)
        # Menos confiança em áreas distantes. Preservar o volume e escurecer o fundo.
        x,y,z=P.T
        conf=np.exp(-(dist[:,0]/.072)**2)
        base=np.clip(.021+.032*y+.012*np.cos(14*z),.008,.052)[:,None]*[.91,.88,1.4]
        col=col*conf[:,None]+base*(1-conf[:,None])
        if nome.startswith('roda'):
            rad=np.hypot(y+.193,z-pivos[nome][2])
            pneu=(rad>.123)|(x<.358)
            col[pneu]=np.minimum(.019,col[pneu]*.58+.002)
            col[~pneu]=np.minimum(.16,col[~pneu]+.006)
        if nome=='chassi':
            # Evitar manchas do chão na parte inferior e nos dentes.
            baixo=(y<-.085)&(z<.775)
            col[baixo]=np.minimum(col[baixo],.065)
            col[(z<-.74)&(x<.19)]=np.minimum(col[(z<-.74)&(x<.19)],.015)
            col[(z>.85)&(y<-.013)]=np.minimum(col[(z>.85)&(y<-.013)],.058)
        np.savez('cor_'+nome+'.npz',C=np.maximum(col,.0018),conf=conf,espelho=v[:,0]<-.012)
        print(nome,len(ids),len(v),np.percentile(col,[10,50,90]))
if __name__=='__main__':
    pintar()