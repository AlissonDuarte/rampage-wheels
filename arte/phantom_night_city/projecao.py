"""Projeção dos vértices na foto com oclusão e correção local de perspectiva."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import camera
import cv2,numpy as np
from scipy.spatial import cKDTree
from scipy.interpolate import RBFInterpolator
p=np.load('cam.npy')
pivos=np.load('pivos.npz')
def raster(v,t):
    # Coordenadas baricêntricas. Agrupar por tamanho limita o custo das caixas.
    a,b,c=v[t].transpose(1,0,2)
    mi=np.maximum(np.floor(np.minimum(np.minimum(a,b),c)[:,:2]).astype(int),0)
    ma=np.minimum(np.ceil(np.maximum(np.maximum(a,b),c)[:,:2]).astype(int),[2047,1151])
    w,h=(ma-mi+1).T
    zbuf=np.full((1152,2048),np.inf,np.float32)
    for k in range(23):
        ids=np.flatnonzero((w*h>=2**k)&(w*h<2**(k+1))&(w>0)&(h>0))
        size=max(1,250000//(2**k))
        for l in range(0,len(ids),size):
            i=ids[l:l+size,None]
            n=np.arange((w[i]*h[i]).max())
            x=mi[i,0]+n%w[i];y=mi[i,1]+n//w[i]
            u=b[i]-a[i];r=c[i]-a[i]
            D=u[:,:,0]*r[:,:,1]-u[:,:,1]*r[:,:,0]
            D[np.abs(D)<1e-12]=1e-12
            X=x-a[i,0];Y=y-a[i,1]
            A=(X*r[:,:,1]-Y*r[:,:,0])/D
            B=(Y*u[:,:,0]-X*u[:,:,1])/D
            ok=(A>=0)&(B>=0)&(A+B<=1)&(y<=ma[i,1])
            Z=a[i,2]+A*u[:,:,2]+B*r[:,:,2]
            np.minimum.at(zbuf,(y[ok],x[ok]),Z[ok])
    return zbuf
def depth():
    z=np.full((1152,2048),np.inf,np.float32)
    for name in pivos:
        o=np.load(name+'.npz')
        z=np.minimum(z,raster(camera.proj(o['V'],p),o['F']))
    np.save('depth.npy',z)
    m=z<10
    z[~m]=5
    gx,gy=[cv2.Sobel(z,cv2.CV_32F,*a,ksize=3)/8 for a in [(1,0),(0,1)]]
    s=1/np.sqrt(1+(gx*760)**2+(gy*760)**2)
    I=np.uint8(np.clip(60+s*(110-50000*gx+95000*gy),20,250))
    I[~m]=0
    J=cv2.cvtColor(I,cv2.COLOR_GRAY2BGR)
    for i in range(300,1700,100):
        cv2.line(J,(i,100),(i,1149),(80,90,80));cv2.putText(J,str(i),(i,95),0,.5,(150,255,100))
    for i in range(100,1150,100):
        cv2.line(J,(300,i),(1700,i),(80,90,80));cv2.putText(J,str(i),(260,i),0,.5,(150,255,100))
    cv2.imwrite('forma.png',J[:,250:1700])
if __name__=='__main__':
    depth()