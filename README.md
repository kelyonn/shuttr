<p align="center">
  <img src="docs/readme/banner.svg" width="100%" alt="Shuttr: a digicam viewfinder showing a flash-lit mirror ball with an orange '03 10 28 date stamp.">
</p>

<p align="center">
  <b>The digicam you never had, in your pocket.</b><br>
  <sub>Hard flash. CCD colour. A little noise. An orange date stamp in the corner. A camera app that shoots like 2003, rendered on the GPU the moment you press the shutter.</sub>
</p>

<p align="center">
  <sub>
    <a href="#overview">OVERVIEW</a> &nbsp;·&nbsp;
    <a href="#quick-start">QUICK START</a> &nbsp;·&nbsp;
    <a href="#the-cameras">THE CAMERAS</a> &nbsp;·&nbsp;
    <a href="#how-a-photo-is-developed">HOW A PHOTO IS DEVELOPED</a> &nbsp;·&nbsp;
    <a href="#how-a-look-is-made">HOW A LOOK IS MADE</a> &nbsp;·&nbsp;
    <a href="#status">STATUS</a>
  </sub>
</p>

<br>

<table>
  <tr>
    <td><sub>PLATFORM</sub><br><b>Android first</b></td>
    <td><sub>STACK</sub><br><b>Flutter + fragment shaders</b></td>
    <td><sub>PHOTO CAMERAS</sub><br><b>5</b></td>
    <td><sub>TAPE LOOKS</sub><br><b>3</b></td>
    <td><sub>ADS</sub><br><b>None. One-time unlock.</b></td>
  </tr>
</table>

<p align="center">
  <img src="docs/readme/demo.gif" width="100%" alt="A test scene developed through Shuttr's digicam look on the real renderer.">
</p>

## Overview

Most "vintage" camera apps are a filter with a nostalgic name. Shuttr is the opposite approach: five cameras, each modelled on the documented behaviour of a real one, and tuned side by side against real reference photos.

It shoots photos and video, develops them on the GPU, and keeps everything on your phone.

## Quick start

Flutter (stable) and the Android SDK.

```bash
flutter pub get
flutter run
```

Develop your own photos through every camera, at full size, on the real renderer:

```bash
PHOTO_DIR=~/photos SHEET_DIR=/tmp/out flutter test test/looks/photo_sheet_test.dart
```

Photograph every screen, upright and sideways, on an Android emulator: run the **Emulator walk** action, or put `[emulator]` in a commit message on a branch.

## The cameras

| Camera | Modelled on | What gives it away |
|---|---|---|
| **Digi '03** | A 3 to 5 MP CCD compact | A cool flash that burns the subject and loses the room. Skies that run out to white with a violet line on the edges, thin sharpening halos, fine colour noise, blocky orange digits. |
| **Disposable** | A single-use film camera | Warm and punchy with green in the shadows, soft corners, round grain, now and then a light leak. |
| **Instant** | An instant film print | Creamy and faded, milky blacks, a white frame with the thick bottom border. |
| **Point & Shoot 35** | A lab-scanned 35mm compact | Highlights that roll off, flattering skin, a red-orange glow around lights, a glowing date back. |
| **Cine 800T** | Tungsten cinema negative | Cool by day, near neutral under bulbs, teal shadows, a strong red halo round every light. |

**On tape:** VHS (smeared colour, tracking bands, a head-switch tear, 9 kHz mono with hiss), MiniDV (crisp, cool, a timecode), and Digi '03's camcorder mode. Each look changes the sound as well as the picture.

## How a photo is developed

```mermaid
flowchart LR
    s(["shutter"]) --> cap["full-res capture"] --> geo["orient · downscale<br/>crop to format"]
    geo --> sh["one shader pass<br/>image + LUT + grain + leaks"]
    sh --> st["date stamp<br/>and frame"] --> jpg["JPEG at the<br/>camera's quality"] --> save["save with seed<br/>and settings"]
```

The whole look is a single fragment-shader pass, driven by a `LookSpec`, in the order a real camera would impose it:

| # | Stage | What it models |
|:-:|---|---|
| 1 | Geometry | The whole sensor in, 5 to 6 MP out: a compact's file, not a phone's |
| 2 | Lens | Colour fringing and softness, worst in the corners |
| 3 | Phone undo | Takes back the phone's HDR and its smeared colour noise |
| 4 | Flash | Metered, in stops: near things lift, the room behind falls away, black stays black |
| 5 | Light that spills | Bloom, film's red-orange halation, violet fringe on blown edges |
| 6 | Sensor or film | A hard clip for CCD, a soft shoulder for film |
| 7 | Colour | A 3D LUT per camera |
| 8 | Noise | Sensor noise that is mostly colour, or film grain that is thickest in the mid-tones, both louder at night |
| 9 | Processing | Sharpening on edges only, so skin and sky stay clean |
| 10 | Overlays | Light leaks and dust from a stored seed, then the drawn date stamp |

Stages 2 to 6 run in linear light, where they happen in a real camera. The noise, edge and halo levels are set against about fifty real 1999 to 2010 compact-camera files.

> [!TIP]
> The random seed is saved with every photo, so re-developing it reproduces the same leak and the same grain. Your accident stays your accident.

## How a look is made

1. **Reference.** Ten or more scenes on the real camera, or the closest available, and the same scenes on the test phone.
2. **LUT.** Fit a colour LUT from the pairs. Colour only: never grain, flash or sharpness.
3. **Tune** everything else on a debug slider screen, side by side with the reference.
4. **Bake** the values into the camera's spec file, with golden test images.
5. **Blind test.** Can five people tell it from the real thing?
6. **Freeze.** A tuned look only changes with a new golden image and an explicit note.

Nine more cameras were built and then cut, because five good ones beat fourteen that blur together.

## Status

Feature-complete for v1 photo and video on a Galaxy S20 FE. The next gate is the blind test. Store release (signing, billing, renaming the placeholder app ID) is parked until it passes.

<details>
<summary><b>Repository layout</b></summary>
<br>

```
lib/features/camera    the camera screen
lib/features/looks     LookSpec, registry, render pipeline, date stamp
lib/core/ui            the page layouts, upright and sideways
lib/features/video     tape looks and the Tapes roll
lib/features/gallery   gallery, viewer, share
lib/features/import    apply a look to an existing photo
lib/features/dump      photo-dump export
shaders/               look.frag, preview.frag
tool/                  LUT, texture and sound generators, the emulator walk
test/                  pipeline tests and golden images
```

</details>

<details>
<summary><b>Documents</b></summary>
<br>


</details>
