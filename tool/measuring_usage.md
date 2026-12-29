# Measuring battery, CPU and memory use

Compares the three values of `locationUpdateMode` with an app that does not start the service.
Use a real phone. An emulator has no real battery, so its numbers mean nothing.

## Android

One run for each mode, at least two hours long. Overnight is better.

**Before the first run**

- Turn on USB debugging, and Google Location Accuracy in the location settings.
- Stop other apps that use this plugin. The script refuses to start while one runs its service.
- Find the phone's serial number with `adb devices`.

**Each run**

1. Plug the phone in, unlock it and start a mode: `baseline`, `highAccuracy`, `balanced` or `off`.
   `--zone` is the center of a 200 m zone. Use the same one every time, for example your home.

   ```bash
   python3 -I tool/measure_usage.py start <serial> balanced --zone=<lat>,<lng>
   ```

2. Unplug the phone when the script says so. Leave it in the same place, with the screen off.
3. Plug it in again and collect right away. Android can clear the numbers once the phone is full.

   ```bash
   python3 -I tool/measure_usage.py collect <serial>
   ```

**After the last run**

```bash
python3 -I tool/measure_usage.py report
```

prints a table to compare the modes with. `clean <serial>` removes the app from the phone.

Keep the runs comparable: the same phone, place, Wi-Fi and mobile data, and roughly the same battery
level. Do two or three runs of each mode if you can; the report shows the median.

### What the numbers mean

| Column | Source |
|---|---|
| App, mAh per hour | Android's estimate for the app. It depends on the power profile the manufacturer supplied, so compare modes with it, not phones |
| Whole phone, mAh per hour | Measured by the battery, with everything else the phone did. Subtract `baseline` |
| App CPU | Processor time of the app |
| GPS on | Time Android had GPS on for the app |
| App memory | One reading (PSS) at the end of the run |

A phone that lies still can save power that a moving one cannot, so say in the README that the
numbers are for a phone at rest.

## iOS

Apple has no command that reports the battery use of one app, so this is done by hand and is less
precise. It needs a signed build, one for each mode:

```bash
cd example && flutter run --release -t integration_test/usage_app.dart "--dart-define=USAGE_ROUTE=/usage?mode=balanced&lat=<lat>&lng=<lng>"
```

1. Allow location "Always" and check that the app shows `started=true zone=added`.
2. Write down the battery level, unplug the phone and leave it alone for at least four hours.
3. Write down the battery level again, and the app's share under Settings > Battery.

Keep Low Power Mode off, and read the level right after you unplug the phone. The level has whole
percentages only, so give `off` and `baseline` the same, long time: overnight is better. Note the battery's
maximum capacity too, because a worn battery loses more percent for the same use.

For CPU and memory, attach Instruments (Activity Monitor template) to the app for a few minutes.
