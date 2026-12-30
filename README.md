# Manga Live
An iPhone app with a browser inside: open a page with a comic, press play, and one narrator voice reads the bubbles, highlights them and moves along. Everything runs on the phone; nothing that is read leaves it or is kept.

- `ios/` the app (XcodeGen, SwiftUI). `ios/get_runtime.sh` fetches ONNX Runtime. Built by `.github/workflows/ios.yml` on GitHub's Mac, unsigned.
- `test/` pages drawn by `draw_pages.py`, what the PC version finds on them (`expected.json`), two made-up sites. The app must find the same as the PC version.

Parts from others: bubble finder [ogkalu/comic-text-and-bubble-detector](https://huggingface.co/ogkalu/comic-text-and-bubble-detector) (Apache-2.0), text models PP-OCRv6 small from PaddleOCR via RapidOCR (Apache-2.0), ONNX Runtime (MIT), word list [dwyl/english-words](https://github.com/dwyl/english-words) (Unlicense), word counts [FrequencyWords](https://github.com/hermitdave/FrequencyWords) (CC BY-SA 4.0), test fonts Bangers, Comic Neue, Comic Relief (OFL).
