#!/bin/bash
# ONNX Runtime 1.24.4 for iPhone, Microsoft's own build, from its NuGet package (the usual CocoaPods address has a wrong certificate since December 2026).
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p Frameworks; cd Frameworks
curl -fsSL --retry 3 -o ort.zip https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.24.4/microsoft.ml.onnxruntime.1.24.4.nupkg
unzip -qjo ort.zip runtimes/ios/native/onnxruntime.xcframework.zip
echo "9820e0efc95bab1d131515b48dc8f7eb86e3674b82fbb377222ba452fc0362dc  onnxruntime.xcframework.zip" | shasum -a 256 -c -
unzip -qo onnxruntime.xcframework.zip; rm ort.zip onnxruntime.xcframework.zip; ls
