# Plan: detect open/closed with an I2C range sensor

Status: planned. Not implemented.

## Why

Garager doesn't know whether the door is open. It reports `presumed_state`,
a guess that flips on every toggle it sends. Presses from the wall button,
the remote, a stopped or reversed door (e.g. the safety sensors), and any
test presses all make the guess wrong. A distance sensor would let garager
report the door's real state.

## Hardware

An I2C time-of-flight or ultrasonic range sensor (exact model TBD, e.g. a
VL53L0X/VL53L1X). Wire it to the Pi's I2C1 bus:

| Sensor | Pi pin |
| ------ | ------ |
| VIN    | 3.3V, pin 1 (check the board accepts 3.3V) |
| GND    | GND, pin 9 |
| SDA    | GPIO2, pin 3 |
| SCL    | GPIO3, pin 5 |

The relay keeps GPIO17 (pin 11). Use soldered or locking connectors, not loose
jumpers: loose jumpers to the relay caused intermittent failures already.

Mounting: on the ceiling near the opener, pointing down into the door's path.
An open door slides overhead between the sensor and the floor, so the sensor
reads a short distance when open and the floor (or a parked car) when closed.
Alternatively, mount it on the wall facing the door's bottom edge.

## Plan

1. **Enable I2C on the Pi.** `hardware.i2c.enable = true` (gives the `i2c`
   group and `/dev/i2c-*`), plus `dtparam=i2c_arm=on` in the firmware
   `config.txt`. `config.txt` is only written by `image`, not `deploy`, so an
   existing Pi needs it added by hand once (mount `/dev/disk/by-label/FIRMWARE`)
   or a reflash. Add `i2c-tools` and confirm the sensor with `i2cdetect -y 1`.
2. **Read the sensor.** Either a small script in `bin/` using an existing
   CLI/library for the chosen sensor, or Ruby talking to `/dev/i2c-1`
   directly. Poll every second or so, and smooth over a few readings.
3. **Report real state.** Map distance to `open`, `closed`, or `moving`
   (between thresholds, or changing) and report it as a new `door_state`
   status. Keep `presumed_state` until `door_state` has proven itself, then
   drop it.
4. **Use it.** Make `air_out` and `delayed_toggle` check the real state
   instead of assuming. Add `open` and `close` actions that only press when
   the door isn't already in that state. Optionally retry or alert when a
   press doesn't change the state in time (e.g. relay or wiring trouble).
5. **Config.** `"rangeSensor": { "bus": 1, "address": "0x29", "openBelowMm":
   ..., "closedAboveMm": ... }` in `config/pi.json`, with thresholds found by
   measuring after mounting. Advertise `door_state` only when configured.
6. **Test.** Fake sensor readings in specs, and the VM test with a fake
   reader script.

## Open questions

- The exact sensor model, its address, and voltage.
- Mounting spot, and whether a parked car or the door's travel confuses it.
