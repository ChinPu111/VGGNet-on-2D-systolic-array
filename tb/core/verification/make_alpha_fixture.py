"""Create small synthetic chained layers for controller/checker self-tests."""
from pathlib import Path
import numpy as np
from prepare_data import activation_pack,convolution,requant_pool,dump,audit

def weight_pack(w):
    co,ci,_,_=w.shape
    a=w.reshape(co//8,8,ci//8,8,9).transpose(4,0,2,1,3)&15
    return np.sum(a<<(4*np.arange(8)),axis=-1).reshape(-1).tolist()

def make_fixture(directory):
    data=directory/'data';generated=directory/'generated'
    data.mkdir(parents=True,exist_ok=True)
    layers=[(1,64,64,4,1),(2,64,8,2,0),(3,8,64,2,0),(4,64,8,2,1)]
    rng=np.random.default_rng(2842026)
    x=rng.integers(0,16,size=(64,4,4),dtype=np.int64)
    for layer,ci,co,width,pool in layers:
        dump(data/f'act_layer{layer}_in.txt',activation_pack(x),32)
        w=rng.integers(-8,8,size=(co,ci,3,3),dtype=np.int64)
        m=np.resize(np.array([-31,17,64,3,2048,13,-2048,0],dtype=np.int64),co)
        n=np.resize(np.array([0,7*4096,15*4096,-7*4096,1,2048,14*4096,2*4096+2048],dtype=np.int64),co)
        dump(data/f'weight_layer{layer}.txt',weight_pack(w),32)
        mn=[]
        for start in range(0,co,8):
            mn.append(sum((((int(m[c])&16383)<<18)|(int(n[c])&262143))<<(32*(c-start))
                          for c in range(start,start+8)))
        dump(data/f'mn_layer{layer}.txt',mn,256)
        x=requant_pool(convolution(x,w),m,n,pool,12)
    dump(data/'act_layer4_out.txt',activation_pack(x),32)
    audit(data,generated,12,layers)
    return data,generated

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('output',type=Path)
    a=p.parse_args();make_fixture(a.output)
