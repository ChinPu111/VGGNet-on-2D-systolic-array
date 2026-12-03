"""Audit the checked-in VGG layer data and export Part 1/reference mappings.

Pure NumPy integer convolution independently checks every next-layer golden.
Original data and RTL are never changed. Run before the ModelSim drivers.
"""
from pathlib import Path
import argparse
import csv
import hashlib
import json
import numpy as np

LAYERS=[(1,64,64,32,1),(2,64,128,16,0),(3,128,128,16,1),
        (4,128,256,8,0),(5,256,256,8,0),(6,256,256,8,1),
        (7,256,8,4,0),(8,8,8,4,0),(9,8,512,4,1),
        (10,512,512,2,0),(11,512,512,2,0),(12,512,512,2,1)]

def words(path,bits,count=None):
    result=[]
    with path.open() as stream:
        for number,line in enumerate(stream,1):
            s=line.split('#',1)[0].split('//',1)[0].strip()
            if not s: continue
            if len(s)!=bits or set(s)-{'0','1'}:
                raise ValueError(f'{path}:{number}: expected one known {bits}-bit binary word')
            result.append(int(s,2))
    if count is not None and len(result)!=count:
        raise ValueError(f'{path}: expected {count} words, got {len(result)}')
    return result

def dump(path,values,bits):
    path.write_text(''.join(f'{int(v)&((1<<bits)-1):0{bits}b}\n' for v in values))

def activation_decode(values,channels,width):
    w=np.asarray(values,dtype=np.int64).reshape(channels//8,width,width)
    return ((w[...,None]>>(4*np.arange(8)))&15).transpose(0,3,1,2).reshape(channels,width,width)

def activation_pack(x):
    channels,height,width=x.shape
    a=x.reshape(channels//8,8,height,width).transpose(0,2,3,1)
    return np.sum(a<<(4*np.arange(8)),axis=-1).reshape(-1).tolist()

def weight_decode(values,cin,cout):
    w=np.asarray(values,dtype=np.int64).reshape(9,cout//8,cin//8,8)
    a=(w[...,None]>>(4*np.arange(8)))&15
    a=np.where(a>=8,a-16,a)
    return a.transpose(1,3,2,4,0).reshape(cout,cin,3,3)

def mn_decode(values,cout):
    m=[];n=[]
    for c in range(cout):
        v=(values[c//8]>>(32*(c%8)))&0xffffffff
        a=v>>18;b=v&((1<<18)-1)
        m.append(a-(1<<14) if a>=1<<13 else a)
        n.append(b-(1<<18) if b>=1<<17 else b)
    return np.asarray(m,dtype=np.int64),np.asarray(n,dtype=np.int64)

def convolution(x,w):
    cout,cin,_,_=w.shape; height,width=x.shape[1:]
    padded=np.pad(x,((0,0),(1,1),(1,1)))
    raw=np.zeros((cout,height*width),dtype=np.int64)
    for kr in range(3):
        for kc in range(3):
            raw+=w[:,:,kr,kc]@padded[:,kr:kr+height,kc:kc+width].reshape(cin,-1)
    return raw.reshape(cout,height,width)

def requant_pool(raw,m,n,pool,fraction):
    q=np.clip((raw*m[:,None,None]+n[:,None,None]+(1<<(fraction-1)))>>fraction,0,15)
    if pool:
        c,h,w=q.shape
        q=q.reshape(c,h//2,2,w//2,2).max(axis=(2,4))
    return q

def raw_pack(x):
    c,h,w=x.shape
    return [sum((int(x[o,r,col])&65535)<<(16*o) for o in range(c))
            for r in range(h) for col in range(w)]

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def audit(data,output,fraction=12,layers=LAYERS):
    output.mkdir(parents=True,exist_ok=True)
    mappings=[]; layer8_raw=None
    for layer,cin,cout,width,pool in layers:
        inp=data/f'act_layer{layer}_in.txt';weight=data/f'weight_layer{layer}.txt';mn=data/f'mn_layer{layer}.txt'
        gold=data/(f'act_layer{layer+1}_in.txt' if layer<layers[-1][0] else f'act_layer{layer}_out.txt')
        out_width=width//2 if pool else width
        a=words(inp,32,cin*width*width//8)
        b=words(weight,32,9*cin*cout//8)
        d=words(mn,256,cout//8)
        expected=words(gold,32,cout*out_width*out_width//8)
        raw=convolution(activation_decode(a,cin,width),weight_decode(b,cin,cout))
        m,n=mn_decode(d,cout)
        computed=activation_pack(requant_pool(raw,m,n,pool,fraction))
        mismatches=sum(a!=b for a,b in zip(computed,expected))
        record={'layer':layer,'input_channels':cin,'output_channels':cout,'width':width,
                'pool':bool(pool),'fraction_bits':fraction,'rounding':'(value + 2^(F-1)) arithmetic-shift-right F, then clamp 0..15',
                'input_file':inp.name,'weight_file':weight.name,'mn_file':mn.name,'golden_file':gold.name,
                'input_words':len(a),'weight_words':len(b),'mn_words':len(d),'output_words':len(expected),
                'input_tiles':cin//8,'output_tiles':cout//8,
                'golden_mismatches':mismatches,'raw_min':int(raw.min()),'raw_max':int(raw.max()),
                'source_sha256':{p.name:sha(p) for p in (inp,weight,mn,gold)}}
        mappings.append(record)
        print(f'Layer {layer:2d}: {cin:3d}->{cout:3d}, {width}x{width}, pool={pool}, golden mismatches={mismatches}',flush=True)
        if layer==8:
            layer8_raw=raw.copy()
            if cin!=8 or cout!=8 or width!=4 or pool: raise ValueError('Part 1 export expects squeezed 8->8, 4x4, no pool')
            if raw.min() < -32768 or raw.max()>32767: raise ValueError('Part 1 sum exceeds 16-bit width')
            dump(output/'layer8_raw.txt',raw_pack(raw),128)
            dump(output/'layer8_relu_raw.txt',raw_pack(np.maximum(raw,0)),128)
            addresses=[k*36+(r+k//3)*6+c+k%3 for r in range(4) for c in range(4) for k in range(9)]
            dump(output/'layer8_acc_address.txt',addresses,11)
    manifest={'status':'PASS_INTEGER_DATA_AUDIT' if not any(r['golden_mismatches'] for r in mappings) else 'FAIL_INTEGER_DATA_AUDIT',
              'fraction_bits':fraction,'layers':mappings,
              'packing':'activations: tile/channel-group, y, x; channel0 least-significant nibble. Weights: kernel, output tile, input tile, output lane; input channel0 least-significant nibble.',
              'mn_packing':'per output channel: signed M[31:18] (14 bits), signed N[17:0] (18 bits); channel0 least-significant 32 bits',
              'meaning':'post-BN/requantization/ReLU/pooling outputs are compared to the next layer input file',
              'provenance_limit':'Integer-file consistency only; does not certify final checkpoint, classifier accuracy or floating prehook equivalence.'}
    if layer8_raw is not None and (data/'activation_tile0.txt').exists():
        native=words(data/'act_layer8_in.txt',32,16)
        padded=[0 if r in (0,5) or c in (0,5) else native[(r-1)*4+c-1] for r in range(6) for c in range(6)]
        old=words(data/'activation_tile0.txt',32,36)
        native_w=words(data/'weight_layer8.txt',32,72)
        split=sum([words(data/f'weight_itile0_otile0_kij{k}.txt',32,8) for k in range(9)],[])
        old_x=activation_decode(old,8,6)[:,1:5,1:5]
        old_raw=convolution(old_x,weight_decode(native_w,8,8))
        manifest['legacy_comparison']={'padded_activation_word_differences':sum(a!=b for a,b in zip(padded,old)),
          'split_weights_equal_layer8':native_w==split,
          'legacy_out_matches_legacy_tile_relu':raw_pack(np.maximum(old_raw,0))==words(data/'out.txt',128,16),
          'action':'Keep legacy activation_tile0/out together. Default Part 1 uses native act_layer8 plus generated raw/ReLU goldens.'}
    (output/'data_map.json').write_text(json.dumps(manifest,indent=2)+'\n')
    with (output/'data_map.csv').open('w',newline='') as stream:
        columns=['layer','input_file','weight_file','mn_file','golden_file','input_channels','output_channels','width','pool','fraction_bits','input_words','weight_words','mn_words','output_words','golden_mismatches']
        writer=csv.DictWriter(stream,fieldnames=columns,extrasaction='ignore');writer.writeheader();writer.writerows(mappings)
    (output/'alpha_layers.txt').write_text(''.join(f'{l} {ci} {co} {w} {p} {fraction}\n' for l,ci,co,w,p in layers))
    if any(r['golden_mismatches'] for r in mappings):
        raise ValueError('Golden mismatch: original files are unchanged; resolve dataset/fixed-point settings before RTL signoff')
    return manifest

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    base=Path(__file__).resolve().parent
    parser.add_argument('--data-dir',type=Path,default=base.parent/'data')
    parser.add_argument('--output-dir',type=Path,default=base/'generated')
    parser.add_argument('--fraction-bits',type=int,default=12)
    a=parser.parse_args()
    if not 1<=a.fraction_bits<=30: parser.error('fraction bits must be 1..30')
    audit(a.data_dir.resolve(),a.output_dir.resolve(),a.fraction_bits)
