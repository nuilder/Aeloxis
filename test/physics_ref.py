# Reference formulas for test/math_test.py (plain Python, independent of the generator in tools/gen_math.py)
import math,random
from decimal import Decimal as Dm,getcontext
getcontext().prec=60
PI60=Dm('3.14159265358979323846264338327950288419716939937510582097494459230781640628620899')
DD=lambda x: Dm(x)               # a double is converted EXACTLY; the reference then calculates with 60 digits (no double rounding in the reference)
def dsin(x):
    x=x%(2*PI60)
    if x>PI60: x-=2*PI60
    t=x; s=x; n=1
    while abs(t)>Dm(10)**-58:
        t=-t*x*x/((2*n)*(2*n+1)); s+=t; n+=1
    return s
def dexp(x): return Dm(x).exp()
c=299792458.0; h=6.62607015e-34; kB=1.380649e-23; NA=6.02214076e23; qe=1.602176634e-19
sigma=2*math.pi**5*kB**4/(15*h**3*c**2); wienb=h*c/(kB*4.965114231744276); Rg=kB*NA
def cases():
    r=random.Random(3); out=[]
    def add(n,args,v): out.append((n,args,v))
    for _ in range(12):
        f=10**r.uniform(8,16); wl=10**r.uniform(-7,-4); T=r.uniform(300,6000); n1=r.uniform(1,2.5); n2=r.uniform(1,2.5)
        add('light_wl',(f,),c/f); add('light_freq',(wl,),c/wl); add('photon_e',(f,),h*f); add('photon_e_wl',(wl,),h*c/wl); add('photon_wl',(1e-19*r.uniform(1,9),),0)
        out[-1]=('photon_wl',out[-1][1],h*c/out[-1][1][0])
        add('planck',(wl,T),float(2*DD(h)*DD(c)*DD(c)/DD(wl)**5/(dexp(DD(h)*DD(c)/(DD(wl)*DD(kB)*DD(T)))-1))); add('wien_peak',(T,),wienb/T); add('stefan',(T,),sigma*T**4)
        a1=r.uniform(0.01,0.5); add('snell',(n1,a1,n2),math.asin(n1*math.sin(a1)/n2)) if n1*math.sin(a1)/n2<1 else None
        lo,hi=min(n1,n2),max(n1,n2)
        add('crit_angle',(hi,lo),math.asin(lo/hi)); add('fresnel_r',(n1,n2),((n1-n2)/(n1+n2))**2); add('brewster',(n1,n2),math.atan(n2/n1))
        fl=r.uniform(0.05,1); do=r.uniform(1.1,5)*fl; add('lens_image',(fl,do),1/(1/fl-1/do)); add('lens_mag',(fl,do),-fl/(do-fl))
        P_=r.uniform(1,1000); rr=r.uniform(0.1,50); add('inv_square',(P_,rr),P_/(4*math.pi*rr*rr)); add('malus',(P_,a1),P_*math.cos(a1)**2)
        al=r.uniform(0.01,3); x=r.uniform(0,5); add('beer',(P_,al,x),float(DD(P_)*dexp(-DD(al)*DD(x))))
        be=r.uniform(-0.9,0.9); add('doppler_light',(f,be),f*math.sqrt((1-be)/(1+be))); add('lorentz',(abs(be),),1/math.sqrt(1-be*be))
        D=r.uniform(0.001,1); add('rayleigh',(wl,D),1.22*wl/D); add('fringe',(wl,rr,D),wl*rr/D); add('slit_min',(wl,D,1.0),math.asin(wl/D)) if wl<D else None
        add('refr_index',(c/n1,),n1)
        m=r.uniform(0.1,10); cc=r.uniform(100,5000); dT=r.uniform(-50,200); k=r.uniform(0.1,400); A=r.uniform(0.01,5); L=r.uniform(0.01,1)
        add('heat_q',(m,cc,dT),m*cc*dT); add('heat_cond',(k,A,dT,L),k*A*dT/L); eps=r.uniform(0.1,1); Te=r.uniform(200,400)
        add('heat_rad',(eps,A,T,Te),eps*A*sigma*(T**4-Te**4)); add('cooling',(T,Te,0.01*k,x),float(DD(Te)+(DD(T)-DD(Te))*dexp(-DD(0.01*k)*DD(x))))
        add('expand',(L,1.2e-5,dT),L*(1+1.2e-5*dT)); add('gas_p',(m,T,L),m*Rg*T/L); add('rms_speed',(T,4.65e-26),math.sqrt(3*kB*T/4.65e-26))
        add('c_to_k',(dT,),dT+273.15); add('k_to_c',(T,),T-273.15); add('c_to_f',(dT,),dT*1.8+32); add('f_to_c',(dT,),(dT-32)/1.8)
        tc=r.uniform(-30,40); add('sound_c',(tc,),331.3*math.sqrt(1+tc/273.15)); add('sound_gas',(1.4,T,0.029),math.sqrt(1.4*Rg*T/0.029))
        fq=r.uniform(20,20000); add('wave_wl',(343.0,fq),343.0/fq); add('wave_v',(fq,wl),fq*wl); add('wave_k',(wl,),2*math.pi/wl); add('wave_w',(fq,),2*math.pi*fq)
        add('wave_y',(m,k,x,a1),float(DD(m)*dsin(DD(k)*DD(x)-DD(a1)))); add('wave_sum',(m,cc,a1),math.sqrt(m*m+cc*cc+2*m*cc*math.cos(a1))); add('beat',(fq,fq+r.uniform(-9,9)),0)
        out[-1]=('beat',out[-1][1],abs(out[-1][1][0]-out[-1][1][1]))
        pr=r.uniform(1e-5,50); add('spl',(pr,),20*math.log10(pr/2e-5)); add('spl_p',(r.uniform(0,120),),0); out[-1]=('spl_p',out[-1][1],float(Dm('2e-5')*Dm(10)**(DD(out[-1][1][0])/20)))
        add('db_i',(r.uniform(1e-12,1),),0); out[-1]=('db_i',out[-1][1],10*math.log10(out[-1][1][0]/1e-12))
        a=r.uniform(20,100); b=r.uniform(20,100); add('db_sum',(a,b),10*math.log10(10**(a/10)+10**(b/10)))
        vo=r.uniform(-30,30); vs=r.uniform(-30,30); add('doppler_s',(fq,343.0,vo,vs),fq*(343.0+vo)/(343.0-vs))
        nn=r.uniform(20,100); add('note',(nn,),440*2**((nn-69)/12)); add('string_f',(0.65,r.uniform(50,100),0.0005),math.sqrt(out[-1][1][0]*0+1)*0)
        out[-1]=('string_f',out[-1][1],math.sqrt(out[-1][1][1]/out[-1][1][2])/(2*0.65))
        add('pipe_open',(L,343.0,3.0),3*343.0/(2*L)); add('pipe_closed',(L,343.0,3.0),(2*3-1)*343.0/(4*L)); z1=r.uniform(100,1000); z2=r.uniform(100,5e6); add('acoustic_r',(z1,z2),float(((DD(z2)-DD(z1))/(DD(z2)+DD(z1)))**2))
    for nm,v in (('ph_c',c),('ph_h',h),('ph_kb',kB),('ph_na',NA),('ph_r',Rg),('ph_sigma',sigma),('ph_wien',wienb),('ph_e',qe),('ph_g',6.67430e-11),('ph_eps0',8.8541878128e-12),('ph_mu0',1.25663706212e-6)): out.append((nm,(),v))
    return out
