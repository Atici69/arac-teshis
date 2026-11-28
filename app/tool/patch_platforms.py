#!/usr/bin/env python3
"""`flutter create .` ile üretilen platform dosyalarına gerekli izinleri ekler.

Kullanım (app/ klasöründe):  python3 tool/patch_platforms.py
Birden fazla çalıştırmak güvenlidir; izinler zaten varsa tekrar eklenmez.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

ANDROID_PERMS = """
    <!-- arac-teshis izinleri -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <queries>
        <intent><action android:name="android.intent.action.DIAL" /></intent>
        <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
    </queries>
"""

IOS_KEYS = """
	<!-- arac-teshis izinleri -->
	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Araç teşhis adaptörüne bağlanmak için Bluetooth gerekir.</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>Size en yakın servisleri göstermek için konumunuz kullanılır.</string>
	<key>NSCameraUsageDescription</key>
	<string>Gösterge panelindeki uyarı lambalarını tanımak için kamera kullanılır.</string>
	<key>NSPhotoLibraryUsageDescription</key>
	<string>Gösterge paneli fotoğrafını galeriden seçebilmeniz için.</string>
	<key>LSApplicationQueriesSchemes</key>
	<array><string>tel</string><string>https</string><string>whatsapp</string></array>
"""

MARKER = "arac-teshis izinleri"


def patch_android():
    f = ROOT / "android/app/src/main/AndroidManifest.xml"
    if not f.exists():
        print("Android klasörü yok, atlandı")
        return
    s = f.read_text(encoding="utf-8")
    if MARKER in s:
        print("Android: zaten ekli")
        return
    s = s.replace("<application", ANDROID_PERMS.lstrip("\n") + "    <application", 1)
    f.write_text(s, encoding="utf-8")
    print("Android: izinler eklendi")


def patch_android_lint():
    # Bazı eklentilerin (image_picker_android) yayın derlemesindeki lint denetimi,
    # yeni Android lint sürümleriyle çöküyor. Bu denetim uygulamanın çalışmasını etkilemez.
    lint_fix = (
        "\n// arac-teshis: eklentilerdeki lintVital görevleri kapalı\n"
        "subprojects {\n"
        "    tasks.matching { it.name.startsWith(\"lintVital\") }.configureEach { enabled = false }\n"
        "}\n"
    )
    for g in [ROOT / "android/build.gradle.kts", ROOT / "android/build.gradle"]:
        if g.exists():
            t = g.read_text(encoding="utf-8")
            if "lintVital" not in t:
                g.write_text(t + lint_fix, encoding="utf-8")
                print(f"Android: {g.name} lint düzeltmesi eklendi")
            break


def patch_ios():
    f = ROOT / "ios/Runner/Info.plist"
    if not f.exists():
        print("iOS klasörü yok, atlandı")
        return
    s = f.read_text(encoding="utf-8")
    if MARKER not in s:
        s = s.replace("<dict>", "<dict>" + IOS_KEYS.rstrip(), 1)
        f.write_text(s, encoding="utf-8")
        print("iOS: izinler eklendi")
    else:
        print("iOS: zaten ekli")

    podfile = ROOT / "ios/Podfile"
    if podfile.exists():
        p = podfile.read_text(encoding="utf-8")
        p = re.sub(r"^#?\s*platform :ios, '[\d.]+'", "platform :ios, '13.0'", p, count=1, flags=re.M)
        podfile.write_text(p, encoding="utf-8")


if __name__ == "__main__":
    patch_android()
    patch_android_lint()
    patch_ios()
    sys.exit(0)
