# Plan: USB camera snapshots

Status: planned. Not implemented.

## Background

Garager used to send a camera snapshot to the control server every 10 seconds
and right after each toggle, shown as the device's `camera` status image. The
last version supported USB (UVC) webcams and the v1/v2 Raspberry Pi camera
module. The camera module on newport-garage died, so all camera support was
removed in the "Remove camera support" commit. That commit's parent is the
place to look for the old code:

- `nix/module.nix`: the `services.garager.camera` options and the
  `garager-camera` service, an ffmpeg loop writing
  `/run/garager-camera/capture.jpg`
- `lib/garager/trigger_client.rb`: `update_camera`, the periodic and
  post-toggle snapshots
- `lib/garager/control_client.rb`: `update_status_image`, which uploads an
  image base64-encoded in an `update_status_image` message
- `lib/garager/capabilities.rb`: the `camera` status image and
  `update_camera` action

Don't bring back the camera module code (legacy firmware camera stack,
`start_x=1` in config.txt, and the kernel pinned to 6.12). A USB webcam needs
none of it.

## Plan

1. **Config.** Add `"camera": "usb"` (or `false`) back to `config/pi.json` and
   the `setup` prompt. Optionally make the device path configurable for Pis
   with more than one video device.
2. **Capture service.** Restore the `garager-camera` ffmpeg loop for USB only:
   `timeout` around each capture, configurable `resolution` and
   `warmupFrames` (cheap webcams also take a few frames to settle exposure),
   the `video` group for the `garager` user, and `v4l-utils` on the Pi for
   debugging (`v4l2-ctl --list-devices`).
3. **Advertise only when present.** Previously the camera capability was
   advertised always, and a placeholder image (`doc/test.jpg`) was sent when
   there was no capture. Instead, only include the `camera` status image and
   `update_camera` action in `Capabilities` when a capture path is configured
   (`GARAGER_CAPTURE_PATH`). Then a camera-less device shows no camera on the
   server at all.
4. **Stale captures.** Skip uploading when the capture file hasn't changed
   since the last upload, so a camera that stops working doesn't keep sending
   the same old frame.
5. **Test.** Extend `nix/tests/module.nix`: with the camera enabled and a
   fake capture file, expect an `update_status_image` message. With it
   disabled, expect no `camera` capability (as the test checks today).

## Open questions

- Which webcam, and where it's mounted. Low light in the garage may call for
  an IR-capable camera or a light.
- Whether a snapshot right after a toggle is enough, or a short burst while
  the door moves would be more useful.
