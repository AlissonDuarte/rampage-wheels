"""Projeção em pixels da referência de trabalho de 2048 x 1152."""
import numpy as np
import cv2
from scipy.optimize import least_squares
def proj(v,p):
    a,e,d,f,ox,oy,r=p
    u=np.array([np.cos(a),0,-np.sin(a)])
    w=np.array([np.sin(a)*np.cos(e),np.sin(e),np.cos(a)*np.cos(e)])
    b=np.cross(w,u)
    x,y,z=(v @ np.stack([u,b,w]).T).T
    k=f/(d-z)
    return np.column_stack([ox+(x*np.cos(r)-y*np.sin(r))*k,oy-(y*np.cos(r)+x*np.sin(r))*k,d-z])
def img(path):
    return cv2.resize(cv2.imread(str(path)),(2048,1152),interpolation=cv2.INTER_AREA)
if __name__=='__main__':
    import sys
    V=np.load('original.npz')['V']
    I=img(sys.argv[1])
    landmarks=np.array([
        [.403,-.194,.497,1105,937],[.403,-.194,-.45,1535,728],
        [.006,.52,.374,912,238],[.195,.463,.02,1230,267],
        [-.012,.35,-.076,1140,349],[.405,.26,-.76,1570,393],
        [-.285,-.148,.93,366,833],[.27,-.148,.93,737,1048],
        [-.012,.102,.86,584,688],[.419,.17,.18,1275,538],
        [-.434,.17,.18,812,450],[.002,.63,-.3,1257,132],
        [.157,.36,.12,1154,381],[-.18,.36,.12,975,353]])
    def err(p):
        return (proj(landmarks[:,:3],p)[:,:2]-landmarks[:,3:]).ravel()
    P=least_squares(err,[.79,.29,3.6,2650,1000,630,0],loss='soft_l1',f_scale=14).x
    print(P,err(P).reshape(-1,2).round())
    np.save('cam.npy',P)
    x,y,z=proj(V,P).T
    M=np.zeros(I.shape[:2],np.float32)
    np.maximum.at(M,(y.round().astype(int),x.round().astype(int)),P[2]-z+2)
    M=cv2.dilate(M,np.ones((5,5),np.uint8))
    h,s,v=cv2.split(cv2.cvtColor(I,cv2.COLOR_BGR2HSV))
    mask=(((h>94)&(h<167))|((s<83)&(v<210))|((v<90)&(s<160))).astype('uint8')
    mask[:110]=0; mask[:130,:800]=0; mask[:, :340]=0; mask[:330,1430:]=0
    mask=cv2.morphologyEx(mask,cv2.MORPH_CLOSE,np.ones((23,23),np.uint8))
    ctr=max(cv2.findContours(mask,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)[0],key=cv2.contourArea)
    mask[:]=0;cv2.drawContours(mask,[ctr],0,1,-1)
    print('IoU',np.sum(mask&(M>0))/np.sum(mask|(M>0)))
    cv2.drawContours(I,[ctr],-1,(0,255,255),2)
    cv2.drawContours(I,cv2.findContours(np.uint8(M>0),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)[0],-1,(0,255,0),2)
    cv2.imwrite('fit.jpg',cv2.resize(I,(1280,720)))
    y,x=np.gradient(cv2.GaussianBlur(M,(11,11),2.4))
    J=np.uint8(np.clip((M*60+x*15500-y*18000),0,255))
    cv2.imwrite('model.png',J[60:1150,300:1700])