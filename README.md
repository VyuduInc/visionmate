# Visionmate

Dating app prototype — single-file HTML/JS installable PWA.

## Live

https://vyuduinc.github.io/visionmate/

Install: tap "Install app" (Android/Chrome) or Share → Add to Home Screen (iOS).

## Run locally

```sh
python3 -m http.server 8765
# open http://localhost:8765/index.html
```

Service worker requires http(s) — opening `index.html` as a file won't register it.

## Roadmap

PWA-first. Wrap with Capacitor for App Store presence later — no rewrite needed.
