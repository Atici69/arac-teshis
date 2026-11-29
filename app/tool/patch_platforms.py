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


APP_NAME = "Göstergem"


def patch_names():
    """Telefonda ve tarayıcıda görünen adı Göstergem yapar (paket kimliği değişmez)."""
    man = ROOT / "android/app/src/main/AndroidManifest.xml"
    if man.exists():
        t = man.read_text(encoding="utf-8")
        t2 = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', t, count=1)
        if t2 != t:
            man.write_text(t2, encoding="utf-8")
            print("Android: uygulama adı ayarlandı")

    plist = ROOT / "ios/Runner/Info.plist"
    if plist.exists():
        t = plist.read_text(encoding="utf-8")
        for key in ("CFBundleDisplayName", "CFBundleName"):
            t = re.sub(rf"(<key>{key}</key>\s*<string>)[^<]*(</string>)", rf"\g<1>{APP_NAME}\g<2>", t, count=1)
        plist.write_text(t, encoding="utf-8")
        print("iOS: uygulama adı ayarlandı")

    index = ROOT / "web/index.html"
    if index.exists():
        t = index.read_text(encoding="utf-8")
        t = re.sub(r"<title>[^<]*</title>", f"<title>{APP_NAME}</title>", t, count=1)
        t = re.sub(r'(name="apple-mobile-web-app-title" content=")[^"]*"', rf'\g<1>{APP_NAME}"', t, count=1)
        t = re.sub(r'(name="description" content=")[^"]*"', r'\g<1>Telefondan araç arıza teşhisi"', t, count=1)
        index.write_text(t, encoding="utf-8")
        print("Web: başlık ayarlandı")

    manifest = ROOT / "web/manifest.json"
    if manifest.exists():
        import json
        m = json.loads(manifest.read_text(encoding="utf-8"))
        m.update({"name": APP_NAME, "short_name": APP_NAME, "background_color": "#F3F5F8",
                  "theme_color": "#0F1B2D", "description": "Telefondan araç arıza teşhisi"})
        manifest.write_text(json.dumps(m, ensure_ascii=False, indent=2), encoding="utf-8")
        print("Web: manifest ayarlandı")


if __name__ == "__main__":
    patch_android()
    patch_android_lint()
    patch_ios()
    patch_names()
    sys.exit(0)
