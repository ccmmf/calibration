import csv
import datetime as dt
import json
from pathlib import Path
import tempfile
import unittest
from audit_logs import audit
from prepare_pilot import calendar, doy

SPEC = json.loads((Path(__file__).parent/'pilot_spec.json').read_text())

class TestCalendarChronology(unittest.TestCase):
    def test_order_and_leap_dates(self):
        # Oracle: the spec's calendar dates, converted to day of year by
        # datetime; 2016 and 2020 are leap years. The field order is cover
        # termination, tillage, planting, harvest, leaf-off, cover planting.
        self.assertEqual(doy(2016,'05-01'),doy(2017,'05-01')+1)
        for system in ['annual','rice']:
            s=SPEC[system]
            for variant in s['variants']:
                for year in range(2016,2024):
                    lines=calendar(SPEC,system,year,variant)
                    self.assertEqual({int(x.split()[0]) for x in lines},{year})
                    events=[((dt.date(year,1,1)+dt.timedelta(days=int(x.split()[1])-1)).strftime('%m-%d'),
                             x.split()[2]) for x in lines]
                    leafoff=(dt.date.fromisoformat(f"{year}-{s['cash_harvest']}")+dt.timedelta(days=1)).strftime('%m-%d')
                    chronology=[(s['tillage'],'till'),(s['cash_establishment'],'plant'),
                                (s['cash_harvest'],'harv'),(leafoff,'leafoff')]
                    if variant=='cover':
                        if year>SPEC['evaluation_years'][0]:
                            chronology.insert(0,(s['cover_termination'],'harv'))
                        chronology.append((s['cover_establishment'],'plant'))
                    for event in chronology:
                        self.assertEqual(events.count(event),1,(system,variant,year,event))
                    positions=[events.index(event) for event in chronology]
                    self.assertEqual(positions,sorted(positions),(system,variant,year))

class TestLogAudit(unittest.TestCase):
    def test_counts_sipnet_warning_lines(self):
        # Oracle: SIPNET v2.2.0 (3ccc41c) format strings. logWarning prefixes
        # "[WARNING] "; balance.c writes two lines per nitrogen-balance failure;
        # sipnet.c ensureNonNegative writes the clamp line with "value %8.5f".
        nitrogen=('[WARNING] Nitrogen balance check failed (delta=%.6f, Y: %d D: %d T: %4.2f)\n'
                  % (-0.004162,2016,275,0.0)
                  +'[WARNING] preTot %.7f postTot %.7f input %.7f output %.7f clamped %.7f delta %.7f\n'
                  % (12.5,12.495838,0.0,0.0,0.0,-0.004162))
        clamp=('[WARNING] Non-negative stock constraint applied for %s (value %8.5f set to zero) year %d day %d time %6.3f\n'
               % ('soilC',-0.00123,2016,100,12.0))
        with tempfile.TemporaryDirectory() as tmp:
            workspace=Path(tmp); task=workspace/'14_prep8'
            for variant,text in [('preparation',nitrogen),('baseline',nitrogen+clamp)]:
                (task/variant).mkdir(parents=True); (task/variant/'run.log').write_text(text)
            (workspace/'summary').mkdir()
            (workspace/'tasks.json').write_text(json.dumps(
                [dict(path=str(task),site_id='14',prep_years=8,variants=['baseline'])]))
            audit(workspace)
            with (workspace/'summary/log_audit.csv').open() as f:
                preparation,baseline=csv.DictReader(f)
        self.assertEqual([preparation[k] for k in ['warnings','nitrogen_balance_warnings','clamp_warnings']],['2','1','0'])
        self.assertEqual([baseline[k] for k in ['warnings','nitrogen_balance_warnings','clamp_warnings']],['3','1','1'])
        self.assertEqual(baseline['carbon_balance_warnings'],'0')
        self.assertAlmostEqual(float(baseline['max_nitrogen_delta']),0.004162)
        self.assertAlmostEqual(float(baseline['max_reported_clamp']),0.00123)

if __name__=='__main__': unittest.main()
