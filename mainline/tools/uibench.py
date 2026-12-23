# measure the phone's interface: finger swipes on the touch screen, frames (GPU jobs), GPU time and CPU time per process
import glob,struct,time,subprocess,os,re,sys
ev=[d for d in glob.glob("/sys/class/input/event*") if re.search("ft5|edt",open(d+"/device/name").read(),re.I)][0]
f=open("/dev/input/"+os.path.basename(ev),"wb",buffering=0); tid=[100]
def w(t,c,v): f.write(struct.pack("qqHHi",0,0,t,c,v))
def swipe(x0,y0,x1,y1,dur=0.25,hz=60):
    tid[0]+=1; n=max(2,int(dur*hz)); t0=time.time()
    for i in range(n+1):
        k=i/n; x=int(x0+(x1-x0)*k); y=int(y0+(y1-y0)*k)
        if i==0: w(3,47,0); w(3,57,tid[0]); w(1,330,1)
        w(3,53,x); w(3,54,y); w(3,0,x); w(3,1,y); w(0,0,0)
        d=t0+dur*(i+1)/n-time.time(); d>0 and time.sleep(d)
    w(3,57,-1); w(1,330,0); w(0,0,0)
for p in glob.glob("/sys/bus/platform/drivers/panfrost/*/profiling"): open(p,"w").write("1")
HZ=os.sysconf("SC_CLK_TCK")
def procs():
    r={}
    for d in os.listdir("/proc"):
        if d.isdigit():
            try: s=open(f"/proc/{d}/stat").read()
            except OSError: continue
            c=s[s.index("(")+1:s.rindex(")")]; q=s[s.rindex(")")+2:].split(); r[int(d)]=(c,int(q[11])+int(q[12]))
    return r
def irq():
    t=0
    for l in open("/proc/interrupts"):
        if "panfrost-job" in l or l.rstrip().endswith("job"): t+=sum(int(x) for x in l.split()[1:5])
    return t
gp=[p for p in subprocess.run(["pgrep","-x","phoc"],capture_output=True,text=True).stdout.split()][-1:]
def gpu():
    t={}
    for p in gp:
        for q in glob.glob(f"/proc/{p}/fdinfo/*"):
            try: s=open(q).read()
            except OSError: continue
            c=re.search(r"drm-client-id:\s*(\d+)",s)
            if c: t[c[1]]=sum(int(x) for x in re.findall(r"drm-engine-\w+:\s*(\d+) ns",s))
    return sum(t.values())/1e9
def cpu():
    a=[int(x) for x in open("/proc/stat").readline().split()[1:]]; return sum(a),a[3]+a[4]
def phase(name,act,dur=1.6):
    p0,i0,g0,c0,t0=procs(),irq(),gpu(),cpu(),time.time(); act()
    last=irq(); tl=time.time(); act_end=time.time(); gaps=[]
    while time.time()-t0<dur:
        time.sleep(0.02); i=irq(); n=time.time()
        if i!=last: act_end=n; last=i
    t=time.time()-t0; p1,i1,g1,c1=procs(),irq(),gpu(),cpu(); by={}
    for k,(c,v) in p1.items():
        o=p0.get(k,(c,0))[1]
        if v>o and k!=os.getpid(): by[c]=by.get(c,0)+v-o
    m=act_end-t0; fr=(i1-i0)/J
    print("%-14s moving %.2f s, %3.0f frames = %4.1f/s, GPU %3.0f %%, CPU %3.0f %% of 4 cores | %s"%(name,m,fr,fr/max(m,.1),100*(g1-g0)/max(m,.1),100*(1-(c1[1]-c0[1])/max(1,c1[0]-c0[0])),", ".join("%s %d%%"%(c,100*v/HZ/t) for c,v in sorted(by.items(),key=lambda x:-x[1])[:6])),flush=True)
J=float(os.environ.get("J","2"))
if __name__=="__main__":
    phase("nothing",lambda:None,3)
    for r in range(int(sys.argv[1]) if len(sys.argv)>1 else 3):
        phase("overview open",lambda:swipe(360,1275,360,500))
        phase("overview close",lambda:swipe(360,60,360,60+0) or swipe(360,1275,360,600) if 0 else swipe(360,1275,360,500))
        phase("panel open",lambda:swipe(360,4,360,800))
        phase("panel close",lambda:swipe(360,1240,360,300))
