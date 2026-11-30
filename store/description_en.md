# VisionGuard — Store Description (English)

Copy the parts you need into itch.io, Uptodown, and Microsoft Store Partner Center.
Per-store character limits are in `store/README.md`. Privacy URL: `https://<backend-domain>/privacy`.

## Name

VisionGuard

## Tagline (≤ 80 characters)

Catch screen eye strain early — on-device detection, no images sent.

## Short description (≤ 250 characters)

VisionGuard watches for signs of eye strain while you use your screen — blink rate, eye closure, and
face distance — and reminds you to blink, sit back, or take a 20-20-20 break. Camera frames stay on
your device.

## Long description

Long hours in front of a screen leave eyes dry, sore, and tired. VisionGuard helps you notice it
sooner.

**How it works**
VisionGuard uses your front camera or webcam to compute a few simple numbers: how often you blink per
minute, how long your eyes stay closed (PERCLOS), and how close your face is to the screen. These are
combined into a 0–100 fatigue score. When the score rises or a habit becomes risky, VisionGuard shows
an unobtrusive reminder.

**Features**
- Blink reminders when your blink rate drops too low.
- Distance reminders when your face gets too close to the screen.
- 20-20-20 break reminders (every 20 minutes, look 20 feet away for 20 seconds) with look-away
  verification.
- Quick calibration so eye and distance thresholds fit your face and camera.
- Daily statistics and 7/30-day trends: screen time, average blink rate, distance, score, and breaks.
- AI Advice: 2–3 practical tips from your summary numbers (only numbers are sent, never images).
- Snooze and Focus Mode (30–120 minutes) for meetings and presentations.
- Windows: runs in the system tray and can start automatically when you sign in.
- Android: a 2-minute Eye Check session for a quick check-up.
- Camera-free Timer Mode if you prefer not to use the camera.

**Privacy first**
Camera frames are processed only in device memory and are never stored or sent anywhere. A
camera-active indicator is always visible. No ads and no analytics trackers. Full privacy policy:
https://<backend-domain>/privacy

**Credits**
You get 2 free AI Monitoring Days every month. After that, each day uses 1 credit; credits can be
bought through Midtrans (QRIS, e-wallets, virtual accounts — Indonesia). Timer Mode is always free.
<!-- Remove the next sentence once production payments are live: -->
This version runs in **demo mode**: payments use the Midtrans Sandbox and no real money is charged.

**Platform notes**
<!-- Keep while Windows still uses DummyFaceAnalyzer (HANDOFF §6). -->
- Android: on-device face detection with MediaPipe Face Landmarker.
- Windows: live camera preview, but face detection is still in **simulation mode** (metrics are
  simulated) until Windows camera image streaming is supported. 20-20-20 reminders, Timer Mode,
  statistics, tray, and autostart work fully.

**Important**
VisionGuard is not a medical device and does not provide diagnoses. If eye discomfort persists, see
an eye-care professional.

## Features (short list, for Microsoft Store "Product features", ≤ 200 characters each)

- Blink, screen-distance, and 20-20-20 break reminders
- 0–100 eye-fatigue score from blinks, PERCLOS, and face distance
- On-device camera processing — images are never sent
- Daily statistics and 7/30-day trends
- AI Advice from summary numbers
- Focus Mode and snooze
- System tray and autostart (Windows)
- Camera-free Timer Mode

## Keywords

eye strain, eye fatigue, 20-20-20, break reminder, blink, ergonomics, productivity
