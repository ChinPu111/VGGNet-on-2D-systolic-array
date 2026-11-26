"""Validate drivers/checkers without changing RTL; self-tests are labelled.

No network, credentials, desktop automation, training or RTL changes occur.
Only fixtures emulate missing hardware; production runners exclude them.
"""
from pathlib import Path
import argparse
import csv
import hashlib
import json
import shutil
import subprocess
from make_alpha_fixture import make_fixture
from prepare_data import audit

BASE=Path(__file__).resolve().parent
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--repo',type=Path,default=BASE.parents[2])
p.add_argument('--modelsim-bin',type=Path,default=Path('F:/modelsim_ase/win32aloem'))
p.add_argument('--smoke-only',action='store_true')
p.add_argument('--skip-audit',action='store_true')
a=p.parse_args();repo=a.repo.resolve();vsim=a.modelsim_bin/'vsim.exe'
results_dir=BASE/'results';results_dir.mkdir(exist_ok=True)
rtl_files=[f for f in (repo/'rtl').rglob('*') if f.is_file()]
rtl_hashes={str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in rtl_files}
if not a.skip_audit: audit(repo/'tb/core/data',BASE/'generated')
fixture_data,fixture_vectors=make_fixture(results_dir/'alpha_fixture')

def tq(value):
    value=str(value).replace('\\','/')
    if any(c in value for c in '{}\n\r'):raise ValueError('Unsafe Tcl word')
    return '{'+value+'}'

def compile_design(name,sources,defines=()):
    directory=results_dir/name;directory.mkdir(exist_ok=True)
    script=directory/'compile.do'
    script.write_text('\n'.join(['onerror {quit -code 1}',
        'if {![file isdirectory work]} {vlib work}','vmap work work',
        'vlog -sv '+' '.join(defines)+' '+' '.join(map(tq,sources)),
        'quit -code 0'])+'\n')
    r=subprocess.run([str(vsim),'-c','-l','compile.log','-do',str(script)],
                     cwd=directory,capture_output=True,text=True,timeout=90)
    text=r.stdout+r.stderr;(directory/'compile_console.txt').write_text(text)
    if r.returncode or 'Errors: 0, Warnings: 0' not in text:
        print(text);raise SystemExit('Compile failed or produced warnings: '+name)
    return directory

rtl=['core.v','corelet.v','L0.v','OFIFO.v','mac_array.v','sfp.v','cell/mac.v',
     'cell/mac_row.v','cell/mac_tile.v','cell/fifo_depth64.v',
     'mem/sram_32b_w2048.v','mem/sram_128b_w2048.v']
part1=compile_design('part1_build',[repo/'tb/core/core_tb_v2.tb',BASE/'fixtures/part1_writeback_harness.sv']+
                      [repo/'rtl'/name for name in rtl])
alpha=compile_design('alpha_build',[repo/'tb/core/core_alpha.tb',BASE/'fixtures/alpha_reference_core.sv'],
                     ['+define+ALPHA_TEAM_CORE'])
alpha_data=compile_design('alpha_data_build',[repo/'tb/core/core_alpha.tb'])

cases=[]
native=['+DATA_DIR='+str(repo/'tb/core/data'),'+VECTOR_DIR='+str(BASE/'generated')]
E=['+TB_EMULATE_WRITEBACK','+TB_SELF_TEST']
F=['+DATA_DIR='+str(fixture_data),'+VECTOR_DIR='+str(fixture_vectors),'+TB_SELF_TEST']
def case(name,build,top,plus,params,success,marker,status_file,scope):
    cases.append((name,build,top,plus,params,success,marker,status_file,scope))
case('part1_native_basic',part1,'core_tb work.part1_writeback_harness',native+['+BASIC_ONLY'],[],True,'PASS_BASIC_ONLY','summary.csv','actual RTL, incomplete Part 1')
case('part1_missing_writeback',part1,'core_tb work.part1_writeback_harness',native,[],False,'SFU_RAW_WRITEBACK','summary.csv','actual RTL: expected missing hardware')
case('part1_native_contract',part1,'core_tb work.part1_writeback_harness',native+E,[],True,'PASS_TB_CONTRACT','summary.csv','controller self-test only')
case('alpha_contract',alpha,'core_alpha_tb',F,[],True,'ALPHA RESULT','alpha_summary.csv','controller self-test only, independent reference core')
case('alpha_data_shapes',alpha_data,'core_alpha_tb',F+['+DATA_CHECK_ONLY'],[],True,'ALPHA RESULT','alpha_summary.csv','file shape check only, no DUT')
case('alpha_missing_interface',alpha_data,'core_alpha_tb',native,[],False,'ALPHA_INTERFACE_REQUIRED','alpha_summary.csv','expected missing start/done interface')
if not a.smoke_only:
    case('part1_legacy_basic',part1,'core_tb work.part1_writeback_harness',native+['+DATASET=legacy','+BASIC_ONLY'],[],True,'PASS_BASIC_ONLY','summary.csv','legacy compatibility, actual RTL')
    case('part1_mapping_precision_fault',part1,'core_tb work.part1_writeback_harness',native+['+BASIC_ONLY'],['-gMN_FRACTION_BITS=11'],False,'VERIFICATION_FAILED','summary.csv','actual RTL, deliberately wrong host mapping')
    case('part1_raw_source_fault',part1,'core_tb work.part1_writeback_harness',native+E+['+TB_BAD_RAW_SOURCE'],[],False,'SFU_RAW_WRITEBACK','summary.csv','controller self-test fault')
    case('part1_relu_source_fault',part1,'core_tb work.part1_writeback_harness',native+E+['+TB_BAD_RELU_SOURCE'],[],False,'SFU_RELU_WRITEBACK','summary.csv','controller self-test fault')
    for name,flag,marker in [
      ('alpha_input_tile_fault','TB_SKIP_INPUT_TILES','ALPHA_OUTPUT'),
      ('alpha_output_tile_fault','TB_SKIP_OUTPUT_TILES','ALPHA_OUTPUT'),
      ('alpha_mn_fault','TB_IGNORE_MN','ALPHA_OUTPUT'),
      ('alpha_signed_m_fault','TB_UNSIGNED_M','ALPHA_OUTPUT'),
      ('alpha_round_fault','TB_NO_ROUND','ALPHA_OUTPUT'),
      ('alpha_pool_fault','TB_BAD_POOL','ALPHA_OUTPUT'),
      ('alpha_chain_fault','TB_BREAK_CHAIN','CHAIN_INPUT'),
      ('alpha_timeout','TB_STALL_DONE','LAYER_TIMEOUT'),
      ('alpha_done_unknown','TB_UNKNOWN_DONE','DONE_X')]:
        params=['-gLAYER_TIMEOUT=20'] if flag=='TB_STALL_DONE' else []
        case(name,alpha,'core_alpha_tb',F+['+'+flag],params,False,marker,'alpha_summary.csv','controller self-test fault')
    def copy_data(name,filename,transform):
        out=results_dir/name;out.mkdir(exist_ok=True)
        for src in fixture_data.iterdir():
            if src.is_file():shutil.copyfile(src,out/src.name)
        target=out/filename;target.write_text(transform(target.read_text()))
        return ['+DATA_DIR='+str(out),'+VECTOR_DIR='+str(fixture_vectors),'+TB_SELF_TEST']
    bad_golden=copy_data('wrong_golden_data','act_layer2_in.txt',lambda s:('1' if s[0]=='0' else '0')+s[1:])
    short=copy_data('short_weight_data','weight_layer1.txt',lambda s:'\n'.join(s.splitlines()[:-1])+'\n')
    case('alpha_bad_golden',alpha,'core_alpha_tb',bad_golden,[],False,'ALPHA_OUTPUT','alpha_summary.csv','controller self-test bad reference')
    case('alpha_short_weights',alpha,'core_alpha_tb',short,[],False,'FILE_SHORT','alpha_summary.csv','strict parser fault')

results=[]
for name,build,top,plus,params,success,marker,status_file,scope in cases:
    out=results_dir/name;out.mkdir(exist_ok=True);script=out/'run.do'
    module=top.split()[0]
    script.write_text('\n'.join(['onerror {quit -code 1}',
      f'proc finished {{}} {{set passed 0; catch {{set passed [examine -radix unsigned sim:/{module}/completed]}}; if {{$passed eq "1"}} {{quit -code 0}} else {{quit -code 1}}}}',
      'onbreak {finished}',
      'vsim -onfinish stop -voptargs=+acc '+' '.join(params)+' work.'+top+' '+
      ' '.join(map(tq,plus+['+OUTPUT_DIR='+str(out)])),
      'run -all','finished'])+'\n')
    r=subprocess.run([str(vsim),'-c','-l',str(out/'transcript.log'),'-do',str(script)],
                     cwd=build,capture_output=True,text=True,timeout=120)
    text=r.stdout+r.stderr;(out/'console.txt').write_text(text)
    passed=(r.returncode==0 if success else r.returncode!=0) and marker in text
    summary=None
    if (out/status_file).exists() and (out/status_file).stat().st_size:
        with (out/status_file).open(newline='') as stream:summary=next(csv.DictReader(stream))
    if success:
        passed=passed and summary is not None and summary['errors']=='0'
        if name=='part1_native_contract':
            passed=passed and summary['host_mapping_checks']=='16' and summary['part1_completed']=='0'
        if name=='alpha_contract':
            passed=passed and summary['status']=='PASS_TB_CONTRACT' and summary['alpha_completed']=='0'
            passed=passed and summary['checked_layers']=='4' and summary['chained_transitions']=='3'
            passed=passed and summary['host_activation_loads']=='1'
            passed=passed and all(int(summary[k])>0 for k in ['input_tiled_layers','output_tiled_layers','both_tiled_layers','pooled_layers','unpooled_layers'])
        if name=='alpha_data_shapes':passed=passed and summary['status']=='PASS_DATA_SHAPES_ONLY' and summary['alpha_completed']=='0'
    result={'case':name,'expected_outcome_passed':bool(passed),'simulator_exit':r.returncode,
            'expected_simulation_pass':success,'scope':scope,'marker':marker,'summary':summary}
    results.append(result);print(json.dumps(result),flush=True)
assert rtl_hashes=={str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in rtl_files},'RTL changed'
(results_dir/'results.json').write_text(json.dumps(results,indent=2)+'\n')
if not all(r['expected_outcome_passed'] for r in results):raise SystemExit('Regression failed; inspect results/<case>/console.txt')
print(f'All {len(results)} expected outcomes passed. Reference-core/emulation passes are NOT real RTL signoff. RTL unchanged.')
