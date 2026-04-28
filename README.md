# Kinglet Thermographic Viewer

MATLAB real-time thermographic viewer for the Kinglet InAsSb infrared detector (640×512). Displays calibrated temperature images with radiometric measurement points and 1-point NUC correction.

## Viewer Variants

| Script | Description |
|---|---|
| `Kinglet_viewer.m` | Full thermographic viewer — live temperature display at 9 measurement points, 1-point NUC radiometric correction, FPS monitoring |
| `Kinglet_viewer_light.m` | Lightweight raw pixel viewer — live frames with min/max pixel values and FPS display |
| `Kinglet_viewer_with_auto_integration_control.m` | Extended viewer with real-time auto-integration parameter tuning panel and histogram display |

## Quick Start

```matlab
>> cd('D:\Alon\Matlab shortcuts\Alon drafts\Kinglet thermographic viewer')
>> Kinglet_viewer
```

## Files

### Core

| File | Description |
|---|---|
| `Kinglet_viewer.m` | Main thermographic viewer GUI |
| `Kinglet_viewer_light.m` | Lightweight raw viewer |
| `Kinglet_viewer_with_auto_integration_control.m` | Viewer with auto-integration controls |
| `connect.m` | Camera and COM port connection sequence (DALSA + COM2) |
| `communicationTests.m` | Connection validation (ping, temp, Tint) |

### Calibration & Correction

| File | Description |
|---|---|
| `collect_1point_nuc_radiometry.m` | 1-point NUC radiometric data collection — stabilizes frames, averages captures, computes per-pixel error corrections |
| `BPR_function_version_1.m` | Bad Pixel Replacement using neighbor interpolation |
| `BadPixels.mat` | Bad pixels map |
| `Err.mat` | Per-pixel error correction table |
| `Rbb.mat` | Blackbody response calibration table |
| `Rlens.mat` | Lens response calibration table |

### Detector Control

| File | Description |
|---|---|
| `set_integration.m` | Get/set detector integration time (manual, auto, or read) |
| `set_auto_integration_time.m` | Automatic integration time algorithm — adjusts exposure based on pixel histogram |
| `read_fpa_temp.m` | Read FPA temperature via serial (5th-order polynomial conversion) |
| `pelicanDcomunication.m` | Low-level Pelican-D UART protocol |
| `checksum.m` | Packet checksum utility |

### Data Capture

| File | Description |
|---|---|
| `grab_frames_seq.m` | Capture 128 frames, average, and save with metadata (Tint, FPA temp) |

### Utilities

| File | Description |
|---|---|
| `Thermistors_control.m` | Debug script to read 3 thermistor temperatures via COM3 |

## Hardware Setup

| Interface | Device | Config |
|---|---|---|
| Camera | Teledyne DALSA (Sapera SDK) | KINGLET.ccf |
| Detector COM | Pelican-D UART | COM2, 115200 baud |
| Thermistors COM | Silicon Labs CP210x | COM3, 115200 baud |

## Calibration Data

The viewer requires four `.mat` calibration tables in the working directory:

- `BadPixels.mat` — Bad pixel locations
- `Err.mat` — Per-pixel radiometric error corrections (from 1-point NUC)
- `Rbb.mat` — Blackbody response lookup
- `Rlens.mat` — Lens response lookup

## Requirements

- MATLAB with Image Acquisition Toolbox
- Teledyne DALSA Sapera SDK
- Camera config: `C:\Program Files\Teledyne DALSA\Sapera\CamFiles\User\KINGLET.ccf`
