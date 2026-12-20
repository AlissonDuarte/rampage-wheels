import numpy as np, cv2
from scipy.optimize import minimize
V=np.load('verts.npy')[::3].astype(np.float64)       # amostra
W,H=1344,756
foto=cv2.imread('C:/Users/alisson/Desktop/tank_skin.jpeg')
hsv=cv2.cvtColor(cv2.resize(foto,(W,H)),cv2.COLOR_BGR2HSV); h,s,v=[hsv[...,i].astype(int) for i in range(3)]
fundo=((h<=22)|(h>=170))&(s>85)
m=(~fundo).astype(np.uint8)*255
m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((5,5),np.uint8)); m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((25,25),np.uint8))
m[:330,900:1060]=0; m[:120,:]=0; m[:, :330]=0     # poste, bandeiras, gramas
m[60:200,440:520]=0
# maior componente
n,lab,st,_=cv2.connectedComponentsWithStats(m); k=1+np.argmax(st[1:,4]); M=(lab==k).astype(np.uint8)
cv2.imwrite('mask_alvo.png',M*255)
def lookat(eye,tgt):
    f=tgt-eye; f/=np.linalg.norm(f); r=np.cross(f,[0,0,1.0]); r/=np.linalg.norm(r); u=np.cross(r,f)
    return np.stack([r,u,f])      # linhas: direita, cima, frente
def proj(p, P, w=W, h=H):
    az,el,d,fov,tx,ty,tz,roll=P
    tgt=np.array([tx,ty,tz]); eye=tgt+d*np.array([np.cos(el)*np.cos(az),np.cos(el)*np.sin(az),np.sin(el)])
    R=lookat(eye,tgt); c=(p-eye)@R.T
    x=c[:,0]; y=c[:,1]; z=c[:,2]
    cr,sr=np.cos(roll),np.sin(roll); x,y=cr*x-sr*y, sr*x+cr*y
    f=0.5*w/np.tan(fov/2)
    ok=z>0.05
    return np.stack([w/2+f*x/np.maximum(z,1e-3), h/2-f*y/np.maximum(z,1e-3)],1), ok
def mascara(P):
    uv,ok=proj(V,P); uv=uv[ok]
    ix=np.round(uv[:,0]).astype(int); iy=np.round(uv[:,1]).astype(int)
    d=(ix>=0)&(ix<W)&(iy>=0)&(iy<H)
    img=np.zeros((H,W),np.uint8); img[iy[d],ix[d]]=1
    img=cv2.dilate(img,np.ones((5,5),np.uint8)); img=cv2.morphologyEx(img,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8))
    return img
def custo(P):
    I=mascara(P); inter=(I&M).sum(); uni=(I|M).sum()
    return 1-inter/uni
# chute: camera a frente-direita (-Y e +X), de cima
melhor=None
for az in np.radians(np.arange(-80,-5,10)):
  for el in np.radians([25,35,45]):
    for d in (2.6,3.2,4.0):
      for fov in np.radians([25,40]):
        P=[az,el,d,fov,0.03,0.0,0.1,0.0]
        c=custo(P)
        if melhor is None or c<melhor[0]: melhor=(c,P)
print('grade',melhor)
P0=np.array(melhor[1])
r=minimize(custo,P0,method='Nelder-Mead',options={'maxiter':900,'xatol':1e-3,'fatol':1e-4})
print(r.fun, list(r.x))
np.save('cam.npy',r.x)
I=mascara(r.x)
o=cv2.resize(foto,(W,H)); o[I>0]=(o[I>0]*0.5+np.array([0,255,0])*0.5).astype(np.uint8)
cv2.imwrite('fit.png',o)
