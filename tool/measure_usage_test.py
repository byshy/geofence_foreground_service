#!/usr/bin/env python3
"""Tests the parts of measure_usage.py that need no phone: python3 tool/measure_usage_test.py"""
import argparse
import contextlib
import io
import json
import os
import tempfile
import unittest
from unittest import mock

import measure_usage as usage

UID = '10321'
CHECKIN = '\n'.join([
    '9,0,i,vers,36,221,A,B',
    '9,0,l,bt,0,7200000,684654,46320680,725378,1798496645989,46223280,627978,4980,2851000,2851000,0',
    '9,0,l,m,56675,0,0',
    '9,0,l,dc,1,2,0,2,57,57,0,0,0,28',
    '9,0,l,pws,4980,57,57,57',
    f'9,{UID},l,cpu,400,164,0',
    f'9,{UID},l,pwi,uid,22.6,0,0,0',
    f'9,{UID},l,sr,-10000,3600000,12',
    f'9,{UID},l,sr,4,99,1',
    '9,10143,l,cpu,999999,999999,0',
    '9,10143,l,sr,-10000,999999,1',
])


def a_run(mode='off', hours=2, **values):
    return {'mode': mode, 'on_battery_ms': hours * usage.HOUR_MS, 'app_mah': 1.0, 'phone_mah': 10.0,
            'app_cpu_ms': 2000.0, 'app_gps_ms': 0, 'memory_mb': 50.0, 'phone': 'A', 'android': '16',
            'screen_on_ms': 0.0, 'warnings': [], **values}


class ParseTest(unittest.TestCase):
    def test_reads_the_app_and_the_phone(self):
        numbers = usage.parse_checkin(CHECKIN, UID)
        self.assertEqual(numbers, {
            'on_battery_ms': 7200000.0, 'screen_on_ms': 56675.0, 'phone_mah': 57.0,
            'capacity_mah': 4980.0, 'app_mah': 22.6, 'app_cpu_ms': 564.0, 'app_gps_ms': 3600000})

    def test_rows_that_android_leaves_out_are_zero(self):
        numbers = usage.parse_checkin(CHECKIN, '10999')
        self.assertEqual((numbers['app_mah'], numbers['app_cpu_ms'], numbers['app_gps_ms']),
                         (0.0, 0.0, 0))

    def test_unreadable_statistics_stop_the_script(self):
        with self.assertRaises(SystemExit):
            usage.parse_checkin('Failed to dump', UID)

    def test_memory(self):
        self.assertEqual(usage.parse_memory('  TOTAL PSS:    51200   TOTAL RSS: 9'), 50.0)
        self.assertEqual(usage.parse_memory('        TOTAL    51200     1'), 50.0)
        self.assertIsNone(usage.parse_memory('No process found'))

    def test_zone(self):
        self.assertEqual(usage.zone('-33.9,151.2'), (-33.9, 151.2))
        for text in ['', '1', 'a,b', '1,2,3', '91,0', '0,181', 'nan,0']:
            with self.subTest(text), self.assertRaises(argparse.ArgumentTypeError):
                usage.zone(text)


class TableTest(unittest.TestCase):
    def test_uses_the_median_per_hour_in_a_fixed_order(self):
        table = usage.table([a_run('off', phone_mah=2.0), a_run('off', phone_mah=100.0),
                             a_run('off', phone_mah=6.0), a_run('baseline')])
        rows = table.splitlines()[2:]
        self.assertTrue(rows[0].startswith('| `baseline` | 1 | 2.0 |'))
        self.assertEqual(rows[1], '| `off` | 3 | 6.0 | 0.5 | 3.0 | 1.0 | 0.0 | 50 |')

    def test_unknown_values(self):
        self.assertIn('unknown', usage.table([a_run(memory_mb=None, phone_mah=None)]))


class CollectTest(unittest.TestCase):
    def collect(self, mode='off', checkin=CHECKIN, alive=True):
        """Returns the saved run and the commands sent to the phone."""
        commands = []

        def adb(serial, *args, check=True):
            commands.append(args)
            if 'batterystats' in args:
                return checkin
            if 'meminfo' in args:
                return 'TOTAL PSS: 51200'
            if 'packages' in args:
                return f'package:{usage.PACKAGE} uid:{UID}\n'
            if 'services' in args:
                return f'ServiceRecord{{1a u0 {usage.PACKAGE}/{usage.SERVICE}}}' if alive else ''
            return 'X\n'

        with tempfile.TemporaryDirectory() as folder:
            pending = os.path.join(folder, 'pending.json')
            with open(pending, 'w') as file:
                json.dump({'mode': mode, 'zone': True}, file)
            with mock.patch.multiple(usage, RESULTS=folder, PENDING=pending, adb=adb), \
                    contextlib.redirect_stdout(io.StringIO()):
                try:
                    usage.collect(argparse.Namespace(serial='S'))
                finally:
                    self.pending_kept = os.path.exists(pending)
            name, = os.listdir(folder)
            with open(os.path.join(folder, name)) as file:
                return json.load(file), commands

    def test_saves_the_run_from_the_current_statistics(self):
        run, commands = self.collect()
        self.assertEqual((run['mode'], run['warnings']), ('off', []))
        self.assertFalse(self.pending_kept)
        # --checkin returns the statistics from before the reset on its first call.
        self.assertIn(('shell', 'dumpsys', 'batterystats', '-c'), commands)

    def test_warns_about_a_run_that_proves_little(self):
        short = CHECKIN.replace(',bt,0,7200000,', ',bt,0,1800000,')
        run, _ = self.collect(checkin=short, alive=False)
        self.assertEqual(run['warnings'], [
            'only 30 minutes long', 'the screen was on for 1 minutes',
            'the service was not running at the end'])

    def test_baseline_has_no_service_to_miss(self):
        self.assertEqual(self.collect(mode='baseline', alive=False)[0]['warnings'], [])

    def test_a_phone_that_was_not_unplugged_can_be_collected_later(self):
        with self.assertRaises(SystemExit):
            self.collect(checkin=CHECKIN.replace(',bt,0,7200000,', ',bt,0,100,'))
        self.assertTrue(self.pending_kept)


if __name__ == '__main__':
    unittest.main()
