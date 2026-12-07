# ThinkSmart View – LineageOS 15.1 speaker fix

Restores the original Lenovo sound (bass, EQ) on a **Lenovo ThinkSmart View (CD-18781Y)** running the unofficial **LineageOS 15.1 "starfire"** build.

On that ROM the speaker sounds thin and harsh, with no bass at all, compared to Lenovo's firmware. No Android-side setting fixes it, because the cause is not in Android: it is the **DSP programming of the speaker amplifier**.

## What's wrong

The speaker is driven by a **TI TAS5782M** amplifier. This chip has its own DSP (biquad EQ, filters), programmed over I²C by the kernel when it boots.

- On Lenovo's firmware (`Lenovo_Kingston_OS_PV_191011_V0.0.35`), the kernel loads Lenovo's speaker tuning into the amp.
- The LineageOS 15.1 build ships its own kernel, and that kernel leaves the amp with a different, mostly neutral coefficient set.

Comparing the amp's coefficient memory (book `0x8C`) on both ROMs while playing shows:

- identical control registers (same DSP program, same 0 dB digital volume);
- **1,824 bytes of different coefficients** spread over 35 pages. For example, Lenovo runs real EQ biquads where LineageOS has pass-through filters;
- these coefficients are fully static (byte-identical across several dumps taken with different tracks), so they are tuning data, not runtime state.

Things that were ruled out along the way, so you don't have to try them:

- swapping the ACDB calibration files (`/vendor/etc/acdbdata`);
- remapping the speaker ACDB id in `audio_platform_info.xml`;
- Android audio effects (the ROM has the EQ effect but no AudioFX UI, which is why Spotify says "equalizer unavailable").

## What this fix does

It writes Lenovo's coefficients back into the amplifier, then does it again at every boot:

- `bin/tasdump`: a small static ARM tool that reads and writes TAS5782M registers through `/dev/i2c-1`, address `0x49`;
- `patch/lenovo_amp_eq.txt`: Lenovo's coefficients for the 35 differing pages (4,200 register writes), captured from a unit running Lenovo's firmware;
- `patch/lenovo_amp_eq.rc`: an init service that runs `tasdump apply` once `sys.boot_completed=1`.

Only the amp's RAM is written. Nothing is flashed, and removing the three files and rebooting returns the device to stock LineageOS behaviour.

Status: tested on one unit. The setting survives long pauses, screen-off and app changes, and is restored at every boot. Please report results from other units.

## Requirements

- ThinkSmart View CD-18781Y with LineageOS 15.1 starfire (`lineage_starfire-userdebug 8.1.0 OPM7.181205.001`).
- On the tablet: **Developer options → USB debugging ON** and **Root access → "ADB only"**. To show Developer options, tap Build number 7 times in Settings → About.
- A PC with `adb`.

## Install (Windows)

1. Pause any playback and set the volume to about 20 %. Lenovo's tuning can sound louder at the same volume setting.
2. Double-click **`install.bat`**.

The script:

1. checks the ROM;
2. gets adb root;
3. makes `/vendor` writable. If needed, it runs `adb disable-verity` and reboots once;
4. installs the three files;
5. applies the calibration immediately.

You should see `4200 registers written`.

## Install (manual / Linux / macOS)

```sh
adb root
adb shell mount -o rw,remount /vendor     # if this fails: adb disable-verity, adb reboot, adb root, retry
adb push bin/tasdump                 /vendor/bin/tasdump
adb push patch/lenovo_amp_eq.txt     /vendor/etc/lenovo_amp_eq.txt
adb push patch/lenovo_amp_eq.rc      /vendor/etc/init/lenovo_amp_eq.rc
adb shell chmod 755 /vendor/bin/tasdump
adb shell chmod 644 /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
adb shell restorecon /vendor/bin/tasdump /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
adb shell sync
adb reboot
```

To check that it ran at boot:

```sh
adb logcat -d | grep -i lenovo_amp_eq   # expect: Service 'lenovo_amp_eq' ... exited with status 0
```

Write to `/vendor`, not `/system`: on this build `/system` does not remount read-write cleanly, and `adb push` hangs.

## Uninstall

Run **`uninstall.bat`**, or delete the three files above and reboot.

## Dump your own amp (advanced)

```sh
adb root
adb push bin/tasdump /data/local/tmp/tasdump
adb shell chmod 755 /data/local/tmp/tasdump
adb shell /data/local/tmp/tasdump dump > amp_dump.txt     # play some audio while dumping
```

The output has one `book page reg value` line per register (hex). It covers book 0 pages 0–1 and book `0x8C` pages `0x00`–`0x3F`. `tasdump apply <file>` writes lines in the same format. The tool always restores book 0 / page 0 when it finishes.

## Build from source

```sh
pip install ziglang
sh tools/build.sh      # -> bin/tasdump (static ARM, no NDK needed)
```

## Disclaimer

Use at your own risk. This writes to the amplifier's DSP memory. The values come from the same hardware running Lenovo's own firmware, but no warranty is given.

The coefficient file is calibration data captured from Lenovo's firmware. The tool source is MIT-licensed (see `LICENSE`).

## Credits

- The LineageOS 15.1 build: deadman96385 and electimon.
- The install guide: pgale.
- The Home Assistant community thread "Lenovo ThinkSmart View ROM/OS Development" (FelixKa and many others).
