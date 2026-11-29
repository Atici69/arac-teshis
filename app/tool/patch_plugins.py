#!/usr/bin/env python3
"""Eski Gradle ayarlı eklentileri yeni Android derleme araçlarına uydurur.

`flutter pub get`ten sonra çalıştırılır (app/ klasöründe):  python3 tool/patch_plugins.py
- usb_serial: jcenter() artık yok → mavenCentral(); namespace eksikse eklenir; compileSdk 35.
Birden fazla çalıştırmak güvenlidir.
"""
import os
import pathlib
import re

CACHE = pathlib.Path(os.environ.get("PUB_CACHE", pathlib.Path.home() / ".pub-cache"))


def patch_usb_serial():
    hits = list(CACHE.glob("hosted/*/usb_serial-*/android/build.gradle"))
    if not hits:
        print("usb_serial bulunamadı, atlandı")
    for g in hits:
        s = g.read_text(encoding="utf-8")
        orig = s
        s = re.sub(r"\bjcenter\(\)", "mavenCentral()", s)
        # Yeni androidx kütüphaneleri en az API 34 ile derlenmeyi istiyor.
        s = re.sub(r"\bcompileSdk(Version)?\s*=?\s*\d+", "compileSdkVersion 35", s)
        if "namespace" not in s:
            pkg = "dev.bessems.usbserial"
            manifest = g.parent / "src/main/AndroidManifest.xml"
            if manifest.exists():
                m = re.search(r'package="([^"]+)"', manifest.read_text(encoding="utf-8"))
                if m:
                    pkg = m.group(1)
            s = re.sub(r"(\nandroid\s*\{)", rf"\1\n    namespace '{pkg}'", s, count=1)
        if s != orig:
            g.write_text(s, encoding="utf-8")
            print(f"düzeltildi: {g}")
        # Yeni AGP, manifestte package özniteliğine izin vermiyor.
        manifest = g.parent / "src/main/AndroidManifest.xml"
        if manifest.exists():
            t = manifest.read_text(encoding="utf-8")
            t2 = re.sub(r'\s+package="[^"]+"', "", t, count=1)
            if t2 != t:
                manifest.write_text(t2, encoding="utf-8")
                print(f"düzeltildi: {manifest}")


if __name__ == "__main__":
    patch_usb_serial()
