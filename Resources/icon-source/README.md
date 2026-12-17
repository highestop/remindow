# Original icon source files

The icon uses original geometry. Two vertical boundaries represent a time window, and the blue completion path meets the right boundary. The colors follow the system palette of Apple Reminders. The artwork was drawn independently of third-party icon libraries.

- `AppIcon.svg` contains the complete static artwork. `symbol.svg` contains the foreground on a transparent background.
- `generate.py` renders the original geometry. It requires Pillow, resvg-py, and macOS `iconutil`.
- `LICENSE.txt` records the artwork's origin and terms of use.

To reproduce the icon, run `python3 Resources/icon-source/generate.py --output <output-directory>` and copy the resulting `AppIcon.icns` into `Resources/`. The app uses a static ICNS icon.
