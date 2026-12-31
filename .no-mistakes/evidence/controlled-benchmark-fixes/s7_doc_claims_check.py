import csv, datetime as dt, hashlib, json, subprocess, sys, collections, re
from pathlib import Path
R=Path('examples/4_controlled_benchmark/results'); ok=True
def check(name, cond, detail):
    global ok; ok&=bool(cond); print(('PASS' if cond else 'FAIL'), '-', name, '::', detail)
rd=lambda p: list(csv.DictReader(open(R/p)))
note=Path('examples/4_controlled_benchmark/RICE_DRYDOWN_FOLLOWUP.md').read_text()
qmd=Path('reports/controlled_benchmark.qmd').read_text()

print('# Item 1: omission minima (RICE_DRYDOWN_FOLLOWUP.md Evidence)')
fu=rd('rice_drydown_followup.csv')
for site in ['413887','535358']:
    b=[r for r in fu if r['site_id']==site and r['candidate']=='source_baseline'][0]
    o=[r for r in fu if r['site_id']==site and r['candidate']=='source_14_day'][0]
    check(f'{site} 14-day omission minimum equals continuous-irrigation baseline', b['minimum_water_ratio']==o['minimum_water_ratio'], f"baseline={b['minimum_water_ratio']} omission={o['minimum_water_ratio']}")
diag=rd('run_diagnostics.csv')
for site,exp in [('413887','1.279'),('535358','1.048')]:
    v=[float(r['min_water_ratio_interruption']) for r in diag if r['site_id']==site and r['variant']=='one_interruption']
    check(f'{site} window minimum (run_diagnostics one_interruption) rounds to {exp}', all(f'{x:.3f}'==exp or round(x,3)==float(exp) for x in v), f'values={v}')
water=Path('reports/generated/controlled/water.md').read_text()
check('water.md lists 1.279 and 1.048 for one_interruption', re.search(r'413887\s*\|\s*8\|one_interruption\s*\|\s*1\.279',water) and re.search(r'535358\s*\|\s*8\|one_interruption\s*\|\s*1\.048',water), 'generated table')
daily=rd('daily_diagnostics.csv')
for site in ['413887','535358']:
    rows=[r for r in daily if r['site_id']==site and r['system']=='rice' and r['prep_years']=='8' and r['variant']=='baseline']
    m=min(rows,key=lambda r: float(r['water_ratio'])); d=dt.date(int(m['year']),1,1)+dt.timedelta(days=int(m['day'])-1)
    win=[float(r['water_ratio']) for r in daily if r['site_id']==site and r['system']=='rice' and r['prep_years']=='8' and r['variant']=='one_interruption' and dt.date(2000,6,15)<=dt.date(2000,*map(int,(dt.date(int(r['year']),1,1)+dt.timedelta(days=int(r['day'])-1)).strftime('%m %d').split()))<=dt.date(2000,6,28)]
    ins=[(dt.date(int(r['year']),1,1)+dt.timedelta(days=int(r['day'])-1), float(r['water_ratio'])) for r in rows]
    ins=min([x for x in ins if '05-15'<=x[0].strftime('%m-%d')<='09-10'], key=lambda x:x[1])
    print(f'      info: {site} archived daily_diagnostics whole-year argmin {d} ({float(m["water_ratio"]):.5f}) is pre-season (before the May 15 planting); in-season argmin {ins[0]} ({ins[1]:.5f})')
    check(f'{site} archived daily diagnostics: in-season (May 15-Sep 10) baseline low is at the May 15, 2021 season start', ins[0]==dt.date(2021,5,15), f'{ins}')
    fdd=[r for r in csv.DictReader(open(R/'forced_drydown_daily.csv')) if r['task']==f'{site}_prep8' and r['scenario']=='baseline']
    fm=min(fdd,key=lambda r: float(r['minimum_water_ratio']))
    b=[r for r in fu if r['site_id']==site and r['candidate']=='source_baseline'][0]
    check(f'{site} forced_drydown_daily baseline minimum equals candidate minimum and falls on 2021-05-15', fm['date']=='2021-05-15' and abs(float(fm['minimum_water_ratio'])-float(b['minimum_water_ratio']))<1e-9, f"min={fm['minimum_water_ratio']} on {fm['date']}")
    print(f'      info: {site} one_interruption daily mean-ratio minimum within Jun 15-28 = {min(win):.4f}')
check('note quotes window minima 1.279 and 1.048 and explains 1.002/0.816', all(s in note for s in ['1.279 and 1.048','1.002 and\n0.816','May 15, 2021']), 'text present in note')

print('\n# Item 3: methane percentages (acceptance table)')
fs=rd('forced_drydown_summary.csv')
dry=[100*(1-float(r['drydown_ch4_ratio'])) for r in fs]; sea=[100*(1-float(r['seasonal_ch4_ratio'])) for r in fs]
check('dry-period decrease range = 94.4%-96.6%', (f'{min(dry):.1f}',f'{max(dry):.1f}')==('94.4','96.6'), f'{min(dry):.3f}%..{max(dry):.3f}% over {len(fs)} rows')
check('seasonal decrease range = 8.4%-10.6%', (f'{min(sea):.1f}',f'{max(sea):.1f}')==('8.4','10.6'), f'{min(sea):.3f}%..{max(sea):.3f}%')
check('acceptance table states 94.4%–96.6% and 8.4%–10.6%', 'falls 94.4%–96.6%; seasonal methane falls 8.4%–10.6%' in note, 'table row text')

print('\n# Item 2: restart segmentation (forced runs)')
adj=rd('forced_water_adjustments.csv'); byscen=collections.defaultdict(set)
for r in adj: byscen[r['scenario']].add(r['date'][5:])
for s,v in sorted(byscen.items()): print(f'      info: {s} external adjustment month-days {min(v)}..{max(v)}')
sys.path.insert(0,'examples/4_controlled_benchmark'); import run_forced_rice_drydown as m
segs=collections.defaultdict(list)
m.run_segment=lambda b,src,run_dir,rin,cl,ev:(segs[run_dir.parent.name].append(run_dir.name) or Path('x'),Path('y'))
m.output_rows=lambda p: []; m.read_restart_value=lambda p,k: 20.0; m.replace_restart_value=lambda *a: None
climate=collections.defaultdict(list); src=Path('413887_prep8'); params={'soilWHC':12.0}
m.run_segmented_scenario(None,src,Path('out'),'baseline',None,climate,{},params,water_intervention=m.NO_WATER_INTERVENTION,drydown_start=m.DRYDOWN_START,drydown_end=m.DRYDOWN_END,reflood_date=m.REFLOOD_DATE)
for scen,spec in m.SCENARIO_SPECS.items():
    kw={k:spec[k] for k in ('water_intervention','drydown_start','drydown_end','reflood_date') if k in spec}
    if 'target_water_ratios' in spec: kw['target_water_ratios']=spec['target_water_ratios']
    try: m.run_segmented_scenario(None,src,Path('out'),scen,None,climate,{},params,**kw)
    except Exception as e: print('      probe error', scen, type(e).__name__, e)
def daily_span(s):
    d=sorted(x.split('-dry-')[1][5:] for x in segs[s] if '-dry-' in x and x.split('-dry-')[1].startswith('2016')); return (d[0],d[-1],len(d)) if d else None
for s in segs: print(f'      info: {s} daily restart segments in 2016 = {daily_span(s)}')
check('baseline restarts daily over June 19-28', daily_span('baseline')==('06-19','06-28',10), str(daily_span('baseline')))
june=[s for s in segs if s!='baseline' and daily_span(s) and daily_span(s)[0]=='06-19']; july=[s for s in segs if s!='baseline' and daily_span(s) and daily_span(s)[0]=='07-15']
check('two June treatments share the baseline segmentation; two July treatments restart July 15-24', len(june)==2 and len(july)==2 and all(daily_span(s)==('07-15','07-24',10) for s in july), f'june={june} july={july}')
check('forced summary: all 5-run support is 2922 days x 8 steps = 23376 rows, identical', all(r['evaluation_days']=='2922' and r['timesteps_per_day']=='8' and r['rows_per_scenario']=='23376' and r['time_support_identical']=='True' and r['initial_pre_treatment_rows_identical']=='True' for r in fs), f'{len(fs)} rows')

print('\n# Item 4: generator provenance')
prov=json.load(open(R/'forced_drydown_provenance.json'))
h=hashlib.sha256(open('examples/4_controlled_benchmark/run_forced_rice_drydown.py','rb').read()).hexdigest()
check('run_forced_rice_drydown.py sha256 matches forced provenance script_sha256', h==prov['script_sha256'], h[:16])
pa=json.load(open(R/'anaerobic_exponent_audit_provenance.json')); ps=json.dumps(pa); hs=re.findall(r'"script_sha256": "([0-9a-f]{64})"',ps)
print('      info: parameter-audit provenance script_sha256 =', hs)
objs=subprocess.run(['git','rev-list','--all','--objects'],capture_output=True,text=True).stdout.split('\n')
blobs={l.split(' ',1)[0] for l in objs if ' ' in l and re.search(r'\.(py|R|r|sh|sge|qmd)$',l)}
found=[b for b in blobs if hashlib.sha256(subprocess.run(['git','cat-file','-p',b],capture_output=True).stdout).hexdigest() in hs]
check('f74a960d... matches no script blob in repository history', hs and hs[0].startswith('f74a960d') and not found, f'{len(blobs)} script blobs hashed across all refs; matches={found}')
check('parameter-audit provenance JSON untouched vs base', subprocess.run(['git','diff','--quiet','86ddeec','HEAD','--',str(R/'anaerobic_exponent_audit_provenance.json')]).returncode==0, 'git diff --quiet')
gen=subprocess.run(['git','diff','--name-only','86ddeec','HEAD','--','examples/4_controlled_benchmark/results'],capture_output=True,text=True).stdout.split()
check('no committed results CSV/JSON edited by the change', gen==[], f'changed results files={gen}')

print('\n# Item 5: clamp sentence (controlled_benchmark.qmd)')
la=rd('log_audit.csv')
check('log_audit.csv has 36 rows, clamp_warnings 0 in all', len(la)==36 and all(r['clamp_warnings']=='0' for r in la), f'rows={len(la)}')
check('carbon_balance_warnings 0 in all rows', all(r['carbon_balance_warnings']=='0' for r in la), '')
check('[WARNING] count is exactly 2x nitrogen-balance count in every log', all(int(r['warnings'])==2*int(r['nitrogen_balance_warnings']) for r in la), f"examples={[ (r['warnings'],r['nitrogen_balance_warnings']) for r in la[:3]]}")
check('max nitrogen residual 0.004162', max(float(r['max_nitrogen_delta']) for r in la)==0.004162, '')
check('qmd no longer claims clamps round to zero; says no clamp logged', 'clamps round to' not in qmd and 'no logged non-negative stock clamps' in qmd, '')
print('\nOVERALL:', 'PASS' if ok else 'FAIL'); sys.exit(0 if ok else 1)
