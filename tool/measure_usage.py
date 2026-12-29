#!/usr/bin/env python3
"""Measures the battery, CPU and memory use of each locationUpdateMode on an Android phone.

Android counts only while the phone is unplugged, so a run has two steps with a cable and
nothing in between:

  python3 -I tool/measure_usage.py start <serial> <mode> --zone <lat>,<lng>
  (unplug the phone, leave it alone with the screen off for two hours or more, plug it in)
  python3 -I tool/measure_usage.py collect <serial>

Modes: baseline (the app without the service), highAccuracy, balanced, off. Then:

  python3 -I tool/measure_usage.py report           a table of all collected runs
  python3 -I tool/measure_usage.py clean <serial>   removes the app from the phone

See tool/measuring_usage.md. Results go to tool/usage_results. They hold no coordinates and no
serial number.
"""
import argparse
import json
import os
import re
import statistics
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXAMPLE = os.path.join(ROOT, 'example')
RESULTS = os.path.join(ROOT, 'tool', 'usage_results')
PENDING = os.path.join(RESULTS, 'pending.json')
PACKAGE = 'com.f2fk.geofence_foreground_service_example'
SERVICE = 'com.f2fk.geofence_foreground_service.GeofenceForegroundService'
ADB = os.path.expanduser('~/Library/Android/sdk/platform-tools/adb')
MODES = ['baseline', 'highAccuracy', 'balanced', 'off']
# Everything is limited to the main user (0): phones with a second one, such as Samsung's Secure
# Folder, refuse commands for all users.

# How batterystats names GPS among the sensors.
GPS_SENSOR = '-10000'
HOUR_MS = 3600 * 1000


def adb(serial, *args, check=True):
    result = subprocess.run([ADB, '-s', serial, *args], capture_output=True, text=True)
    if check and result.returncode:
        sys.exit(f'adb {" ".join(args)} failed: {(result.stderr or result.stdout).strip()}')
    return result.stdout


def running_services(serial):
    """Packages in which the plugin's service runs."""
    dump = adb(serial, 'shell', 'dumpsys', 'activity', 'services')
    return set(re.findall(r'ServiceRecord\{\S+ u\d+ ([\w.]+)/' + re.escape(SERVICE), dump))


def parse_checkin(dump, uid):
    """The totals since the reset, from `dumpsys batterystats -c`."""
    rows = {}
    gps_ms = 0
    for line in dump.splitlines():
        field = line.split(',')
        if len(field) < 5 or field[2] != 'l':
            continue
        owner, kind, values = field[1], field[3], field[4:]
        if owner == '0' and kind in ('bt', 'dc', 'm', 'pws'):
            rows[kind] = values
        elif owner == uid and kind == 'cpu':
            rows['cpu'] = values
        elif owner == uid and kind == 'pwi' and values[0] == 'uid':
            rows['power'] = values[1:]
        elif owner == uid and kind == 'sr' and values[0] == GPS_SENSOR:
            gps_ms = int(values[1])
    if 'bt' not in rows:
        sys.exit('Could not read the battery statistics of this phone.')
    number = lambda kind, index: float(rows[kind][index]) if len(rows.get(kind, [])) > index else None
    cpu = [number('cpu', 0), number('cpu', 1)]
    return {
        'on_battery_ms': number('bt', 1),
        'screen_on_ms': number('m', 0),
        'phone_mah': number('dc', 4),
        'capacity_mah': number('pws', 0),
        # Android leaves a row out when there is nothing to report.
        'app_mah': number('power', 0) or 0.0,
        'app_cpu_ms': sum(value or 0.0 for value in cpu),
        'app_gps_ms': gps_ms,
    }


def parse_memory(dump):
    """Megabytes, or None when the app has no process."""
    match = re.search(r'TOTAL PSS:\s+(\d+)', dump) or re.search(r'^\s*TOTAL:?\s+(\d+)', dump, re.M)
    return int(match[1]) / 1024 if match else None


def build():
    print('Building the app...', flush=True)
    result = subprocess.run(['flutter', 'build', 'apk', '--release', '-t',
                             'integration_test/usage_app.dart'], cwd=EXAMPLE,
                            capture_output=True, text=True)
    if result.returncode:
        sys.exit(result.stdout + result.stderr)
    return os.path.join(EXAMPLE, 'build/app/outputs/flutter-apk/app-release.apk')


def zone(text):
    try:
        lat, lng = (float(part) for part in text.split(','))
    except ValueError:
        raise argparse.ArgumentTypeError('expected <latitude>,<longitude>')
    if not (-90 <= lat <= 90 and -180 <= lng <= 180):
        raise argparse.ArgumentTypeError('not a coordinate')
    return lat, lng


def start(args):
    serial, mode = args.serial, args.mode
    if os.path.exists(PENDING) and not args.force:
        sys.exit('The last run was not collected. Run "collect", or "start --force" to drop it.')
    if mode != 'baseline' and not args.zone and not args.without_zone:
        sys.exit('Pass --zone <lat>,<lng>, the same one for every mode.')
    others = running_services(serial) - {PACKAGE}
    if others:
        sys.exit(f'Stop {", ".join(sorted(others))} first: it runs this plugin too, so its location '
                 'requests would be measured as well.')

    apk = build()
    adb(serial, 'install', '--user', '0', '-r', apk)
    sdk = int(adb(serial, 'shell', 'getprop', 'ro.build.version.sdk'))
    permissions = ['ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION']
    permissions += ['ACCESS_BACKGROUND_LOCATION'] if sdk >= 29 else []
    permissions += ['POST_NOTIFICATIONS'] if sdk >= 33 else []
    for permission in permissions:
        adb(serial, 'shell', 'pm', 'grant', '--user', '0', PACKAGE, f'android.permission.{permission}')

    route = f'/usage?mode={mode}'
    if mode != 'baseline' and args.zone:
        route += f'&lat={args.zone[0]}&lng={args.zone[1]}'
    adb(serial, 'shell', 'am', 'force-stop', '--user', '0', PACKAGE)
    adb(serial, 'logcat', '-c', check=False)
    adb(serial, 'shell', f"am start --user 0 -n {PACKAGE}/.MainActivity --es route '{route}'")
    ready = None
    for _ in range(60):
        time.sleep(1)
        ready = re.findall(r'USAGE_READY (mode=(\w+) started=(\w+) zone=(\w+))',
                           adb(serial, 'logcat', '-d', '-s', 'flutter:I', check=False))
        if ready:
            break
    if not ready:
        sys.exit('The app did not start. Unlock the phone and try again.')
    status, ran, started, added = ready[-1]
    if ran != mode or (mode != 'baseline' and started != 'true'):
        sys.exit(f'The app did not start the service: {status}')
    if added == 'failed':
        sys.exit('The zone could not be added. Turn on Google Location Accuracy in the location '
                 'settings of the phone, and try again.')

    # Let the start of the app pass before counting.
    time.sleep(args.settle)
    adb(serial, 'shell', 'input', 'keyevent', 'KEYCODE_HOME')
    adb(serial, 'shell', 'input', 'keyevent', 'KEYCODE_SLEEP')
    adb(serial, 'shell', 'dumpsys', 'batterystats', '--reset')
    os.makedirs(RESULTS, exist_ok=True)
    with open(PENDING, 'w') as file:
        json.dump({'mode': mode, 'zone': added == 'added'}, file)
    print(f'{mode} is running. Unplug the phone now, leave it alone with the screen off, and run '
          '"collect" as soon as you plug it in again.')


def collect(args):
    serial = args.serial
    if not os.path.exists(PENDING):
        sys.exit('Nothing to collect. Run "start" first.')
    with open(PENDING) as file:
        run = json.load(file)
    # First, before anything else wakes the app up.
    memory = parse_memory(adb(serial, 'shell', 'dumpsys', 'meminfo', PACKAGE))
    alive = PACKAGE in running_services(serial)
    uid = re.search(r'package:' + re.escape(PACKAGE) + r' uid:(\d+)',
                    adb(serial, 'shell', 'pm', 'list', 'packages', '--user', '0', '-U', PACKAGE))
    if not uid:
        sys.exit('The app is not installed on this phone.')
    # Not --checkin: its first call after a reset returns the statistics from before the reset.
    numbers = parse_checkin(adb(serial, 'shell', 'dumpsys', 'batterystats', '-c'), uid[1])
    minutes = numbers['on_battery_ms'] / 60000
    if minutes < 1:
        sys.exit('The phone was not unplugged since "start". Unplug it, wait, and collect again.')

    run.update(numbers, memory_mb=memory,
               phone=adb(serial, 'shell', 'getprop', 'ro.product.model').strip(),
               android=adb(serial, 'shell', 'getprop', 'ro.build.version.release').strip(),
               collected=time.strftime('%Y-%m-%d %H:%M'), warnings=[])
    if minutes < 60:
        run['warnings'].append(f'only {minutes:.0f} minutes long')
    if numbers['screen_on_ms'] and numbers['screen_on_ms'] > numbers['on_battery_ms'] * 0.02:
        run['warnings'].append(f"the screen was on for {numbers['screen_on_ms'] / 60000:.0f} minutes")
    if run['mode'] != 'baseline' and not alive:
        run['warnings'].append('the service was not running at the end')
    path = os.path.join(RESULTS, f"{run['mode']}-{time.strftime('%Y%m%d-%H%M%S')}.json")
    with open(path, 'w') as file:
        json.dump(run, file, indent=2)
    os.remove(PENDING)
    adb(serial, 'shell', 'am', 'force-stop', '--user', '0', PACKAGE)
    print(f'Saved {os.path.relpath(path, ROOT)}')
    for warning in run['warnings']:
        print(f'Warning: {warning}')
    print(table([run]))


def per_hour(run, name):
    value = run[name]
    return None if value is None else value * HOUR_MS / run['on_battery_ms']


def table(runs):
    columns = [
        ('App, mAh per hour', lambda run: per_hour(run, 'app_mah'), '{:.1f}'),
        ('Whole phone, mAh per hour', lambda run: per_hour(run, 'phone_mah'), '{:.1f}'),
        ('App CPU, seconds per hour', lambda run: per_hour(run, 'app_cpu_ms') / 1000, '{:.1f}'),
        ('GPS on, minutes per hour', lambda run: per_hour(run, 'app_gps_ms') / 60000, '{:.1f}'),
        ('App memory, MB', lambda run: run['memory_mb'], '{:.0f}'),
    ]
    lines = ['| Mode | Runs | Hours | ' + ' | '.join(name for name, _, _ in columns) + ' |',
             '|---' * (len(columns) + 3) + '|']
    for mode in MODES:
        same = [run for run in runs if run['mode'] == mode]
        if not same:
            continue
        cells = []
        for _, value, form in columns:
            values = [v for v in map(value, same) if v is not None]
            cells.append(form.format(statistics.median(values)) if values else 'unknown')
        hours = sum(run['on_battery_ms'] for run in same) / HOUR_MS
        lines.append(f'| `{mode}` | {len(same)} | {hours:.1f} | ' + ' | '.join(cells) + ' |')
    return '\n'.join(lines)


def report(args):
    runs = []
    for name in sorted(os.listdir(RESULTS)) if os.path.isdir(RESULTS) else []:
        if name.endswith('.json') and name != os.path.basename(PENDING):
            with open(os.path.join(RESULTS, name)) as file:
                runs.append((name, json.load(file)))
    if not runs:
        sys.exit('No results yet.')
    # Numbers of different phones cannot be compared, let alone averaged.
    for phone in sorted({(run['phone'], run['android']) for _, run in runs}):
        same = [(name, run) for name, run in runs if (run['phone'], run['android']) == phone]
        print(f'\n{phone[0]}, Android {phone[1]} (median of the runs)\n')
        print(table([run for _, run in same]))
        for name, run in same:
            for warning in run['warnings']:
                print(f'\nWarning: {name}: {warning}')


def clean(args):
    adb(args.serial, 'uninstall', PACKAGE)
    print('Removed the app.')


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    command = commands.add_parser('start')
    command.add_argument('serial')
    command.add_argument('mode', choices=MODES)
    command.add_argument('--zone', type=zone)
    command.add_argument('--without-zone', action='store_true', help='measure the service alone')
    command.add_argument('--settle', type=int, default=30, help='seconds before counting starts')
    command.add_argument('--force', action='store_true', help='drop a run that was not collected')
    for name in ('collect', 'clean'):
        commands.add_parser(name).add_argument('serial')
    commands.add_parser('report')
    args = parser.parse_args()
    {'start': start, 'collect': collect, 'report': report, 'clean': clean}[args.command](args)


if __name__ == '__main__':
    main()
