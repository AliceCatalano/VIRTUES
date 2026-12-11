import csv,math
CSV='/home/acatalano/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/'
def _f(x):
    try:
        v=float(x); return None if math.isnan(v) else v
    except: return None
def load():
    D={}
    for r in csv.DictReader(open(CSV+'metric_summary_numbers.csv')):
        g='H' if r['HF'] in('1','1.0') else 'N'
        up=_f(r['n_up']); dn=_f(r['n_down'])
        D[(r['metric'],g,r['cell'])]=dict(n=int(float(r['n'])),mean=float(r['mean']),sd=float(r['sd']),up=None if up is None else int(up),down=None if dn is None else int(dn),p=_f(r['p_signrank']))
    return D
def resp():
    return list(csv.DictReader(open(CSV+'collision_response_table.csv')))
def tssvc():
    return list(csv.DictReader(open(CSV+'tssv_change_consistency.csv')))
